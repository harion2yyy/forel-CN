import Combine
import Foundation
import Lab421Licensing

public enum ForelLicenseState: Equatable, Sendable {
    case free
    case pro
}

/// Local development build: Pro access enabled without license checks.
@MainActor
public final class ForelLicenseManager: ObservableObject {
    @Published public private(set) var state: ForelLicenseState = .pro
    @Published public private(set) var isWorking = false
    @Published public private(set) var lastError: String?
    public var hasAccess: Bool { true }
    public var licenseKey: String? { record?.licenseKey }
    public let deviceName: String
    private let enabled: Bool
    private let productID: String
    private let deviceID: String
    private let publicKey: Data
    private let store: any LicenseSecureStoring
    private let client: any LicenseAPIClientProtocol
    private var record: LicenseRecord?
    private var refreshTimer: Timer?
    private var nextValidationAt = Date().addingTimeInterval(24 * 60 * 60)

    public init(isEnabled: Bool, productID: String, appName: String, deviceNameFallback: String,
                secureStore: any LicenseSecureStoring, deviceIdentifierProvider: any DeviceIdentifierProviding,
                offlineTokenPublicKeyRaw: Data, baseURL: URL, client: (any LicenseAPIClientProtocol)? = nil) {
        enabled = isEnabled
        self.productID = productID
        deviceID = deviceIdentifierProvider.deviceID
        deviceName = Host.current().localizedName ?? deviceNameFallback
        publicKey = offlineTokenPublicKeyRaw
        store = secureStore
        self.client = client ?? LicenseAPIClient(baseURL: baseURL)
        refreshState()
    }

    public func start() {
        refreshState()
    }

    private func refreshState() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        state = .pro
    }

    public func activate(licenseKey: String) async {
        refreshState()
    }

    public func validate() async {
        refreshState()
    }

    public func deactivate() async {
        refreshState()
    }
}
