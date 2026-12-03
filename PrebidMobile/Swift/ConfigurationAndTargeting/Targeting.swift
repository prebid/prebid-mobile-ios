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

import AdSupport
import AppTrackingTransparency
import Foundation
import CoreLocation
import MapKit

/// A class that manages targeting information for ads.
///
/// This class provides properties and methods for setting and retrieving
/// user-specific targeting information, such as user ID, and custom
/// data. It also includes details for OMID (Open Measurement Interface Definition)
/// partner and supports managing user identity links and custom extensions.
///
@objcMembers
public class Targeting: NSObject {
    
    /// A shared instance of the `Targeting` class.
    public static var shared = Targeting()
    
    // MARK: - OMID Partner
    
    /// The name of the OMID partner.
    public var omidPartnerName: String?
    
    /// The version of the OMID partner.
    public var omidPartnerVersion: String?
    
    // MARK: - User Information
    
    /// Placeholder for exchange-specific extensions to OpenRTB.
    public var userExt: [String : AnyHashable]?
    
    // MARK: - COPPA
    
    /// Objective C analog of subjectToCOPPA
    public var coppa: NSNumber? {
        set { UserConsentDataManager.shared.subjectToCOPPA = newValue.boolValue }
        get { UserConsentDataManager.shared.subjectToCOPPA.nsNumberValue }
    }
    
    /// Integer flag indicating if this request is subject to the COPPA regulations
    /// established by the USA FTC, where 0 = no, 1 = yes
    public var subjectToCOPPA: Bool? {
        set { UserConsentDataManager.shared.subjectToCOPPA = newValue}
        get { UserConsentDataManager.shared.subjectToCOPPA }
    }
    
    // MARK: - GDPR
    
    /// The boolean value set by the user to collect user data
    public var subjectToGDPR: Bool? {
        set { UserConsentDataManager.shared.subjectToGDPR = newValue }
        
        get { UserConsentDataManager.shared.subjectToGDPR }
    }
    
    /// Objective-C API
    public func setSubjectToGDPR(_ newValue: NSNumber?) {
        UserConsentDataManager.shared.subjectToGDPR = newValue?.boolValue
    }
    
    /// Objective-C API
    public func getSubjectToGDPR() -> NSNumber? {
        return UserConsentDataManager.shared.subjectToGDPR_NSNumber
    }
    
    // MARK: - GDPR Consent
    
    /// The consent string for sending the GDPR consent
    public var gdprConsentString: String? {
        set { UserConsentDataManager.shared.gdprConsentString = newValue }
        get { UserConsentDataManager.shared.gdprConsentString }
    }
    
    // MARK: - TCFv2
    
    /// The consent string for purposes consent as per TCFv2.
    public var purposeConsents: String? {
        set { UserConsentDataManager.shared.purposeConsents = newValue }
        get { UserConsentDataManager.shared.purposeConsents }
    }
    
    /// Purpose 1 - Store and/or access information on a device
    public func getDeviceAccessConsent() -> Bool? {
        UserConsentDataManager.shared.getDeviceAccessConsent()
    }
    
    /// Returns whether the user has consented to access device data as an `NSNumber`.
    public func getDeviceAccessConsentObjc() -> NSNumber? {
        UserConsentDataManager.shared.getDeviceAccessConsent() as NSNumber?
    }
    
    /// Returns the user's consent for a specific purpose by index.
    public func getPurposeConsent(index: Int) -> Bool? {
        UserConsentDataManager.shared.getPurposeConsent(index: index)
    }
    
    /// Checks if access to device data is allowed.
    public func isAllowedAccessDeviceData() -> Bool {
        UserConsentDataManager.shared.isAllowedAccessDeviceData()
    }
    
    /// Makes the SDK trust the GDPR applicability signal when it decides whether TCF consent
    /// governs access to device data.
    ///
    /// The signal is `subjectToGDPR` if the publisher set it, or otherwise `IABTCF_gdprApplies`
    /// written by the CMP.
    ///
    /// By default (`false`), a TCF Purpose 1 refusal withholds device data, such as the advertising
    /// identifier, even when the signal says GDPR does not apply. Some CMPs write the `IABTCF_` keys
    /// in every region, with `IABTCF_gdprApplies = 0` and an all-zero `IABTCF_PurposeConsents`
    /// outside the EEA.
    ///
    /// When `true` and the signal says GDPR does not apply, the SDK doesn't apply the TCF purposes
    /// and reads device data whatever their values. Nothing changes when GDPR applies or when its
    /// applicability is unknown. Consent strings are still sent unchanged.
    public var trustGDPRApplies: Bool {
        set { UserConsentDataManager.shared.trustGDPRApplies = newValue }
        get { UserConsentDataManager.shared.trustGDPRApplies }
    }
    
    /// This value forces SDK to choose targeting info of the winning bid
    public var forceSdkToChooseWinner : Bool = false
    
    // MARK: - External User Ids
    
    /// Adds a static external user ID, replacing the IDs that have the same `source`.
    ///
    /// IDs from other sources stay in place, so independent integrations can each manage their own ID.
    /// Prefer this over `setExternalUserIds(_:)`, which replaces the whole list.
    ///
    /// For IDs that change during the session (e.g. an identity SDK that refreshes tokens), implement
    /// `ExtendedIdProvider` and register it with `Prebid.register(_:as:)` as `.extendedIds`. Identity
    /// vendors may ship ready-made providers.
    public func addExternalUserId(_ externalUserId: ExternalUserId) {
        extendedIdRegistry.staticProvider.addUserId(externalUserId)
    }
    
    /// Removes the static external user IDs with the given `source`.
    /// IDs from registered providers are not affected.
    public func removeExternalUserId(_ source: String) {
        extendedIdRegistry.staticProvider.removeUserId(source: source)
    }
    
    /// Removes all static external user IDs. IDs from registered providers are not affected.
    public func clearExternalUserIds() {
        extendedIdRegistry.staticProvider.clear()
    }
    
    /// Replaces all static external user IDs with the given list.
    ///
    /// - Warning: Deprecated, will be removed in 4.0. Use `addExternalUserId(_:)`, `removeExternalUserId(_:)`
    ///   or `clearExternalUserIds()` instead. This method replaces the whole list, so it can overwrite IDs
    ///   set by other integrations.
    @available(*, deprecated, message: "This method is deprecated and will be removed in 4.0. Use `addExternalUserId(_:)`, `removeExternalUserId(_:)` or `clearExternalUserIds()` instead. This method replaces the whole list, so it can overwrite IDs set by other integrations.")
    public func setExternalUserIds(_ externalUserIds: [ExternalUserId]) {
        extendedIdRegistry.staticProvider.setUserIds(externalUserIds)
    }
    
    /// Retrieves the static external user IDs in a dictionary format suitable for use in JSON.
    /// Provider IDs and SharedID are not included.
    ///
    /// - Warning: Deprecated, will be removed in 4.0. Use `getExtendedIds()` instead, which returns the IDs
    ///   the SDK adds to bid requests.
    @available(*, deprecated, message: "This method is deprecated and will be removed in 4.0. Use `getExtendedIds()` instead, which returns the IDs the SDK adds to bid requests. This method returns only the static IDs.")
    public func getExternalUserIds() -> [[String: Any]]? {
        let externalUserIds = extendedIdRegistry.staticProvider.externalUserIds
        return externalUserIds.isEmpty ? nil : externalUserIds.map { $0.toJSONDictionary() }
    }
    
    /// Returns the IDs the SDK adds to bid requests, in order: the static IDs, then SharedID when
    /// `sendSharedId` is `true`, then the IDs of the providers registered as `.extendedIds`, in
    /// registration order. An ID is skipped if its source is empty, its JSON is empty or can't be
    /// encoded, or the `"source"` in its JSON differs from its `source`, and so is a provider's ID whose
    /// source is already in the list. Calls `getExtendedIds()` on every provider.
    public func getExtendedIds() -> [ExtendedId] {
        extendedIdRegistry.getAllExtendedIds(sharedId: sendSharedId ? sharedId : nil)
    }
    
    /// The JSON of the IDs that `getExtendedIds()` returns, for a bid request.
    func getExtendedIdJSONs() -> [[String: Any]] {
        extendedIdRegistry.getAllExtendedIdJSONs(sharedId: sendSharedId ? sharedId : nil)
    }
    
    // MARK: - SharedId
    
    /// When true, the SharedID external user id is added to outgoing auction requests.  App developers are
    /// encouraged to consult with their legal team before enabling this feature.
    ///
    /// See `Targeting.sharedId` for details.
    public var sendSharedId: Bool = false
    
    /// A randomly generated Prebid-owned first-party identifier
    ///
    /// Unless reset, SharedID remains consistent throughout the current app session. The same id may also persist
    /// indefinitely across multiple app sessions if local storage access is allowed. SharedID values are NOT consistent
    /// across different apps on the same device.
    ///
    /// - Note: SharedId is only sent with auction requests if `Targeting.sendSharedId` is set to true.
    public var sharedId: ExternalUserId {
        SharedId.sharedInstance.identifier
    }
    
    /// Resets and clears out of local storage the existing SharedID value, after which `Targeting.sharedId` will
    /// return a new randomized value.
    public func resetSharedId() {
        SharedId.sharedInstance.resetIdentifier()
    }
    
    // MARK: - Application Information
    
    /// This is the deep-link URL for the app screen that is displaying the ad. This can be an iOS universal link.
    ///
    /// - Warning: Deprecated, will be removed in 4.0. This value is not sent in the bid request.
    ///   Set `app.content.url` with `setGlobalORTBConfig(_:)` instead.
    @available(*, deprecated, message: "This property is deprecated and will be removed in 4.0. It is not sent in the bid request; use `setGlobalORTBConfig(_:)` to set `app.content.url` instead.")
    public var contentUrl: String?
    
    /// App's publisher name.
    public var publisherName: String?
    
    /// ID of publisher app in Apple’s App Store.
    public var sourceapp: String?
    
    /// App store URL for an installed app
    public var storeURL: String? {
        get { parameterDictionary[PrebidConstants.APP_STORE_URL_SCHEME] }
        set { parameterDictionary[PrebidConstants.APP_STORE_URL_SCHEME] = newValue }
    }
    
    /// Domain name of the app
    public var domain: String?
    
    /// The itunes app id for targeting
    public var itunesID: String?
    
    // MARK: - Location
    
    /// The application location for targeting
    public var location: CLLocation?
    
    // MARK: - Location and connection information
    
    /// CLLocationCoordinate2D.
    /// See CoreLocation framework documentation.
    public var coordinate: NSValue?
    
    /// Number of decimal places to use when rounding latitude/longitude for device geolocation.
    /// Set to nil for full precision (no rounding).
    /// Example usage:
    ///   Targeting.shared.locationPrecision = NSNumber(value: 0) // latitude 37.774929 -> 37.0 (No precision)
    ///   Targeting.shared.locationPrecision = NSNumber(value: 2) // latitude 37.774929 -> 37.77
    ///   Targeting.shared.locationPrecision = nil // latitude 37.774929 -> 37.774929 (full precision)
    public var locationPrecision: NSNumber?
    
    // MARK: - Public Methods
    
    // MARK: Arbitrary ORTB Configuration
    
    /// Sets the global-level OpenRTB configuration string.
    ///
    /// - Parameter ortbConfig: The global-level OpenRTB configuration string to set. Can be `nil` to clear the configuration.
    public func setGlobalORTBConfig(_ ortbConfig: String?) {
        globalORTBConfig = ortbConfig
    }
    
    /// Returns the global-level OpenRTB configuration string.
    public func getGlobalORTBConfig() -> String? {
        globalORTBConfig
    }
    
    /// Adds a parameter to the parameter dictionary with a specified name.
    ///
    /// - Parameters:
    ///   - value: The value of the parameter.
    ///   - withName: The name of the parameter. If `nil`, the parameter is not added.
    public func addParam(_ value: String, withName: String?) {
        guard let name = withName else {
            Log.error("Invalid user parameter.")
            return
        }
        
        if value.isEmpty {
            parameterDictionary.removeValue(forKey: name)
        } else {
            parameterDictionary[name] = value
        }
    }
    
    /// Store location in the user's section
    public func setLatitude(_ latitude: Double, longitude: Double) {
        coordinate = NSValue(mkCoordinate: CLLocationCoordinate2DMake(latitude, longitude))
    }
    
    // MARK: - Access Control List (ext.prebid.data)
    
    /// Adds a bidder to the access control list.
    ///
    /// - Parameter bidderName: The name of the bidder to add.
    public func addBidderToAccessControlList(_ bidderName: String) {
        rawAccessControlList.insert(bidderName)
    }
    
    /// Removes a bidder from the access control list.
    ///
    /// - Parameter bidderName: The name of the bidder to remove.
    public func removeBidderFromAccessControlList(_ bidderName: String) {
        rawAccessControlList.remove(bidderName)
    }
    
    /// Clears all bidders from the access control list.
    public func clearAccessControlList() {
        rawAccessControlList.removeAll()
    }
    
    /// Retrieves the current access control list.
    ///
    /// - Returns: An array of bidder names in the access control list.
    public func getAccessControlList() -> [String] {
        Array(rawAccessControlList)
    }
    
    /// Access control list for external use.
    ///
    /// - Returns: An array of bidder names in the access control list.
    public var accessControlList: [String] {
        Array(rawAccessControlList)
    }
    
    // MARK: - Global User Keywords (user.keywords)
    
    /// Adds a user keyword.
    ///
    /// - Parameter newElement: The keyword to add.
    public func addUserKeyword(_ newElement: String) {
        userKeywordsSet.insert(newElement)
    }
    
    /// Adds multiple user keywords.
    ///
    /// - Parameter newElements: A set of keywords to add.
    public func addUserKeywords(_ newElements: Set<String>) {
        userKeywordsSet.formUnion(newElements)
    }
    
    /// Removes a user keyword.
    ///
    /// - Parameter element: The keyword to remove.
    public func removeUserKeyword(_ element: String) {
        userKeywordsSet.remove(element)
    }
    
    /// Clears all user keywords.
    public func clearUserKeywords() {
        userKeywordsSet.removeAll()
    }
    
    /// Retrieves all user keywords.
    ///
    /// - Returns: An array of user keywords.
    public func getUserKeywords() -> [String] {
        return Array(userKeywordsSet)
    }
    
    // MARK: - Global Data (app.ext.data)
    
    /// Adds application-specific data for a specified key.
    ///
    /// - Parameters:
    ///   - key: The key for the application data.
    ///   - value: The value to add for the specified key.
    public func addAppExtData(key: String, value: String) {
        var values = rawAppExtDataDictionary[key] ?? Set<String>()
        values.insert(value)
        
        rawAppExtDataDictionary[key] = values
    }
    
    /// Updates application-specific data for a specified key with a new set of values.
    ///
    /// - Parameters:
    ///   - key: The key for the application data.
    ///   - value: The set of values to update for the specified key.
    public func updateAppExtData(key: String, value: Set<String>) {
        rawAppExtDataDictionary[key] = value
    }
    
    /// Removes application-specific data for a specified key.
    ///
    /// - Parameter key: The key for the application data to remove.
    public func removeAppExtData(for key: String) {
        rawAppExtDataDictionary.removeValue(forKey: key)
    }
    
    /// Clears all application-specific data.
    public func clearAppExtData() {
        rawAppExtDataDictionary.removeAll()
    }
    
    /// Retrieves all application-specific data.
    ///
    /// - Returns: A dictionary mapping keys to arrays of values.
    public func getAppExtData() -> [String: [String]] {
        rawAppExtDataDictionary.mapValues { Array($0) }
    }
    
    // MARK: - Global Keywords (app.keywords)
    
    /// Adds an application keyword.
    ///
    /// - Parameter newElement: The keyword to add.
    public func addAppKeyword(_ newElement: String) {
        appKeywordsSet.insert(newElement)
    }
    
    /// Adds multiple application keywords.
    ///
    /// - Parameter newElements: A set of keywords to add.
    public func addAppKeywords(_ newElements: Set<String>) {
        appKeywordsSet.formUnion(newElements)
    }
    
    /// Removes an application keyword.
    ///
    /// - Parameter element: The keyword to remove.
    public func removeAppKeyword(_ element: String) {
        appKeywordsSet.remove(element)
    }
    
    /// Clears all application keywords.
    public func clearAppKeywords() {
        appKeywordsSet.removeAll()
    }
    
    /// Retrieves all application keywords.
    ///
    /// - Returns: An array of application keywords.
    public func getAppKeywords() -> [String] {
        return Array(appKeywordsSet)
    }
    
    // MARK: - Internal Properties
    
    /// Dictionary of parameters.
    public var parameterDictionary = [String : String]()
    
    private var userKeywordsSet = Set<String>()
    private var appKeywordsSet = Set<String>()
    
    private var rawAccessControlList = Set<String>()
    private var rawAppExtDataDictionary = [String : Set<String>]()
        
    private var globalORTBConfig: String?
    
    /// The static external user IDs. Providers are registered for all instances, as `.extendedIds`.
    let extendedIdRegistry = ExtendedIdRegistry()
}
