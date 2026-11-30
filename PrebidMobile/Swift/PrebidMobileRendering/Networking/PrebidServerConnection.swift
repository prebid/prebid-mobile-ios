/*   Copyright 2018-2021 Prebid.org, Inc.
 
  Licensed under the Apache License, Version 2.0 (the "License");
  you may not use this file except in compliance with the License.
  You may obtain a copy of the License at
 
  http://www.apache.org/licenses/LICENSE-2.0
 
  Unless required by applicable law or agreed to in writing, software
  distributed under the License is distributed on an "AS IS" BASIS,
  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
  See the License for the specific language governing permissions and
  limitations under the License.
  */

import Foundation

fileprivate let HTTPMethodGET  = "GET"
fileprivate let HTTPMethodHEAD = "HEAD"
fileprivate let HTTPMethodPOST = "POST"

@objcMembers
public class PrebidServerConnection: NSObject, PrebidServerConnectionProtocol, URLSessionDelegate {
    
    // MARK: - Public properties
    
    public private(set) var userAgentService = UserAgentService.shared
    
    var protocolClasses: [URLProtocol.Type] = [] {
        // `URLSessionConfiguration` is copied when the session is created, so a
        // change to the protocol list only takes effect on a rebuilt session.
        didSet { invalidateSession() }
    }
    
    public static let shared = PrebidServerConnection()
    
    static var userAgentHeaderKey: String {
        "User-Agent"
    }
    
    static var contentTypeKey: String {
        "Content-Type"
    }
    
    static var contentTypeVal: String {
        "application/json"
    }
    
    // The key for request's header where Connection places the ConnectionID
    // Must be used only in tests.
    public static var internalIDKey: String {
        "PBMConnectionID"
    }
    
    // The key for request's header of PBM PrebidServerConnection requests
    // Must be used only in tests.
    public static var isPBMRequestKey: String {
        "PBMIsPBMRequest"
    }
    
    // MARK: - Private properties
    
    // The unique identifier of connection. Predominantly uses in tests.
    let internalID = UUID()
    
    // Only bounds requests that don't set their own `timeoutInterval`; see `session`.
    private static let sessionTimeout: TimeInterval = 60
    
    // `URLSession` allows 6 per host by default. HTTP/2 multiplexes, so this only has any
    // effect against an HTTP/1.1 endpoint — but there it caps how many auctions can be in
    // flight at once, and `AdUnit.baseFetchDemand` arms its demand timeout in wall-clock
    // time from the call, so a request still waiting for a connection is already spending
    // that budget. 12 keeps a realistic number of simultaneous ad units in a single wave.
    static let maxConnectionsPerHost = 12
    
    private let sessionLock = NSLock()
    
    private var cachedSession: URLSession?
    
    // MARK: Init
    
    convenience init(userAgentService: UserAgentService) {
        self.init()
        self.userAgentService = userAgentService
    }
    
    deinit {
        invalidateSession()
    }
    
    // MARK: - Public methods
    
    public func fireAndForget(_ resourceURL: String?) {
        guard var request = try? createRequest(resourceURL) else {
            return
        }
        
        request.httpMethod = HTTPMethodGET
        request.timeoutInterval = PrebidConstants.FIRE_AND_FORGET_TIMEOUT
        
        let task = session.dataTask(with: request)
        task.resume()
    }
    
    // HEAD is the same as GET but the server doesn't return a body.
    public func head(_ resourceURL: String?, timeout: TimeInterval, callback: @escaping (PrebidServerResponse) -> Void) {
        getFor(resourceURL, timeout: timeout, headersOnly: true, callback: callback)
    }
    
    public func get(_ resourceURL: String?, timeout: TimeInterval = 0, callback: @escaping (PrebidServerResponse) -> Void) {
        getFor(resourceURL, timeout: timeout, headersOnly: false, callback: callback)
    }
    
    public func post(_ resourceURL: String?, data: Data?, timeout: TimeInterval,
                     callback: @escaping (PrebidServerResponse) -> Void) {
        post(resourceURL, contentType: PrebidServerConnection.contentTypeVal, data: data, timeout: timeout, callback: callback)
    }
    
    public func post(_ resourceURL: String?, contentType: String?,data: Data?, timeout: TimeInterval,
                     callback: @escaping (PrebidServerResponse) -> Void) {
        guard var request = createRequest(resourceURL, failing: callback) else {
            return
        }
        
        request.httpMethod = HTTPMethodPOST
        // `get(_:timeout:)` and its callers pass 0 for "no explicit timeout"; leave the
        // `URLRequest` default in place rather than relying on how URLSession reads a 0.
        if timeout > 0 {
            request.timeoutInterval = timeout
        }
        request.setValue(contentType, forHTTPHeaderField: PrebidServerConnection.contentTypeKey)
        
        let task = session.uploadTask(with: request, from: data) { data, response, error in
            PrebidServerConnection.proccessResponse(request, urlResponse: response, responseData: data, error: error,
                                                    fullServerCallback: callback)
        }
        
        task.resume()
    }
    
    public func download(_ resourceURL: String?, callback: @escaping (PrebidServerResponse) -> Void) {
        guard var request = createRequest(resourceURL, failing: callback) else {
            return
        }
        
        request.setValue(PrebidServerConnection.contentTypeVal, forHTTPHeaderField: PrebidServerConnection.contentTypeKey)
        request.timeoutInterval = PrebidConstants.FIRE_AND_FORGET_TIMEOUT
        
        let task = session.dataTask(with: request) { data, response, error in
            PrebidServerConnection.proccessResponse(request, urlResponse: response,
                                                    responseData: data, error: error, fullServerCallback: callback)
        }
        
        task.resume()
    }
    
    // MARK: Private methods
    
    private func getFor(_ resourceURL: String?, timeout: TimeInterval, headersOnly: Bool,
                        callback: @escaping PrebidServerResponseCallback) {
        guard var request = createRequest(resourceURL, failing: callback) else {
            return
        }
        
        request.httpMethod = headersOnly ? HTTPMethodHEAD : HTTPMethodGET
        if timeout > 0 {
            request.timeoutInterval = timeout
        }
        request.setValue(PrebidServerConnection.contentTypeVal, forHTTPHeaderField: PrebidServerConnection.contentTypeKey)
        
        let task = session.dataTask(with: request) { data, response, error in
            PrebidServerConnection.proccessResponse(request, urlResponse: response,
                                                    responseData: data, error: error, fullServerCallback: callback)
        }
        
        task.resume()
    }
    
    // Static, and the request closures do not capture the connection: the callback must run even when the caller
    // released the connection before the response arrived.
    private static func proccessResponse(_ request: URLRequest, urlResponse: URLResponse?,
                                  responseData: Data?, error: Error?,
                                  fullServerCallback: PrebidServerResponseCallback) {
        
        let serverResponse = PrebidServerResponse()
        
        serverResponse.requestURL = request.url?.path
        serverResponse.requestHeaders = request.allHTTPHeaderFields
        
        // If there is an error, we don't care about the body
        guard error == nil else {
            serverResponse.error = error
            fullServerCallback(serverResponse)
            return
        }
        
        // Get HTTPURLResponse-specific fields
        guard let httpURLResponse = urlResponse as? HTTPURLResponse else {
            serverResponse.error = PBMError.error(message: "Response is not an HTTPURLResponse",
                                                  type: PBMErrorType.serverError)
            fullServerCallback(serverResponse)
            return
        }
        
        var responseHeaders = [String: String]()
        httpURLResponse
            .allHeaderFields
            .forEach { key, value in
                responseHeaders["\(key)"] = "\(value)"
            }
        
        serverResponse.responseHeaders = responseHeaders
        serverResponse.statusCode = httpURLResponse.statusCode
        
        // Body should be ignored if HEAD method was used
        if request.httpMethod != HTTPMethodHEAD {
            guard let responseData = responseData else {
                serverResponse.error = PBMError.error(message: "No data from server", type: PBMErrorType.serverError)
                fullServerCallback(serverResponse)
                return
            }
            
            serverResponse.rawData = responseData
            
            // Attempt to parse if response is JSON
            if let contentType = responseHeaders[PrebidServerConnection.contentTypeKey],
               contentType.contains(PrebidServerConnection.contentTypeVal) {
                do {
                    let json = try Functions.dictionary(from: responseData)
                    serverResponse.jsonDict = json
                } catch let parsingError {
                    let error = PBMError.error(message: "JSON Parsing Error: \(parsingError.localizedDescription)",
                                               type: PBMErrorType.internalError)
                    serverResponse.error = error
                }
            }
        }
        
        fullServerCallback(serverResponse)
    }
    
    /// A single session shared by every request this connection makes.
    ///
    /// `URLSession` keeps its connection pool per session, so creating one per request
    /// forced a fresh DNS + TCP + TLS handshake every time. Reusing one session lets
    /// consecutive requests to the same host ride an already-open connection.
    var session: URLSession {
        sessionLock.lock()
        defer { sessionLock.unlock() }
        
        if let cachedSession = cachedSession {
            return cachedSession
        }
        
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.httpCookieStorage = nil
        // An ephemeral session still caches responses in memory. With a session per request
        // that cache was always empty, but a shared one would answer a repeated tracker URL
        // from memory, and the request would never reach the server.
        config.urlCache = nil
        // Requests carry their own `timeoutInterval`, which takes precedence over this
        // value, so the session-level timeout only has to be permissive enough not to
        // pre-empt them.
        config.timeoutIntervalForRequest = PrebidServerConnection.sessionTimeout
        config.httpMaximumConnectionsPerHost = PrebidServerConnection.maxConnectionsPerHost
        config.protocolClasses = protocolClasses
        
        // Completion handlers run on the session's delegate queue, which is serial unless one
        // is given. With a session per request every response had a queue of its own; a shared
        // serial queue would make each response wait for the one before it, bid responses of
        // other ad units included. The session has no delegate, and each task calls back once,
        // so there is no per-task order to keep. The limit matches the requests one host can
        // have loading at once.
        let callbackQueue = OperationQueue()
        callbackQueue.name = "PrebidServerConnection"
        callbackQueue.maxConcurrentOperationCount = PrebidServerConnection.maxConnectionsPerHost
        
        let session = URLSession(configuration: config, delegate: nil, delegateQueue: callbackQueue)
        
        cachedSession = session
        return session
    }
    
    /// Drops the cached session. `finishTasksAndInvalidate()` lets the requests already in
    /// flight complete and call back, then releases the session and its connections.
    private func invalidateSession() {
        sessionLock.lock()
        let session = cachedSession
        cachedSession = nil
        sessionLock.unlock()
        
        session?.finishTasksAndInvalidate()
    }
    
    // When the request cannot be created, the callback still runs, with the error, so a caller waiting
    // for the response can finish. It runs asynchronously and off the caller's thread, like the callback
    // of a request that was sent.
    private func createRequest(_ strUrl: String?,
                               failing callback: @escaping PrebidServerResponseCallback) -> URLRequest? {
        do {
            return try createRequest(strUrl)
        } catch {
            let serverResponse = PrebidServerResponse()
            serverResponse.error = error
            DispatchQueue.global().async {
                callback(serverResponse)
            }
            return nil
        }
    }
    
    private func createRequest(_ strUrl: String?) throws -> URLRequest {
        guard let strUrl = strUrl else {
            let message = "No resource URL string was provided"
            Log.error(message)
            throw PBMError.error(message: message, type: .invalidRequest)
        }
        
        guard let url = URL.urlWithoutEncoding(from: strUrl) else {
            let message = "URL creation failed for string: \(strUrl)"
            Log.error(message)
            throw PBMError.error(message: message, type: .invalidRequest)
        }
        
        var request = URLRequest(url: url)
        request.setValue(userAgentService.userAgent, forHTTPHeaderField: PrebidServerConnection.userAgentHeaderKey)
        
        // The SDK marks a request and adds the connection ID only for a connection with mocked protocols (tests);
        // otherwise it adds neither header itself. The custom headers below can still carry either name.
        if protocolClasses.count > 0 {
            request.setValue("True", forHTTPHeaderField: PrebidServerConnection.isPBMRequestKey)
            request.addValue(internalID.uuidString, forHTTPHeaderField: PrebidServerConnection.internalIDKey)
        }
        
        // Prebid custom headers
        for (key, value) in Prebid.shared.customHeaders {
            request.addValue(value, forHTTPHeaderField: key)
        }
        
        return request
    }
}
