import AppKit
import Observation
import Sparkle
import SwiftUI

/// Connects Sparkle, which does the actual work, to our own update window and the settings.
@MainActor @Observable
final class Updater: NSObject, SPUUserDriver, NSWindowDelegate {
    enum Phase {
        case offer
        /// `progress` from 0 to 1, nil if unknown.
        case working(String, progress: Double?)
        case failed(String)
    }

    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    /// Result of the last check, for the settings.
    private(set) var status: String?
    private(set) var phase = Phase.offer
    private(set) var newVersion = ""
    private(set) var notes = ""

    var checksAutomatically = true {
        didSet { sparkle.automaticallyChecksForUpdates = checksAutomatically }
    }
    var installsAutomatically = false {
        didSet { sparkle.automaticallyDownloadsUpdates = installsAutomatically }
    }

    @ObservationIgnored private var sparkle: SPUUpdater!
    @ObservationIgnored private var window: NSWindow?
    @ObservationIgnored private var answer: ((SPUUserUpdateChoice) -> Void)?
    @ObservationIgnored private var expectedBytes: UInt64 = 0
    @ObservationIgnored private var loadedBytes: UInt64 = 0

    func start() {
        sparkle = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: nil)
        do { try sparkle.start() } catch { NSLog("Updater: \(error)") }
        checksAutomatically = sparkle.automaticallyChecksForUpdates
        installsAutomatically = sparkle.automaticallyDownloadsUpdates
    }

    // MARK: Actions

    func check() { sparkle.checkForUpdates() }

    func install() {
        phase = .working("Wird geladen …", progress: nil)
        reply(.install)
    }

    func closeWindow() { window?.close() }

    /// Closing the window in any way means "later".
    func windowWillClose(_ notification: Notification) {
        window = nil
        reply(.dismiss)
    }

    private func reply(_ choice: SPUUserUpdateChoice) {
        answer?(choice)
        answer = nil
    }

    private func showWindow(activate: Bool) {
        if window == nil {
            let content = NSHostingController(rootView: UpdateView().environment(self))
            let window = NSWindow(contentViewController: content)
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.title = "Update"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(content.view.fittingSize)
            window.center()
            self.window = window
        }
        if activate { NSApp.activate(ignoringOtherApps: true) }
        window?.orderFrontRegardless()
    }

    // MARK: Sparkle asks, we answer

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) { status = "Suche …" }

    func showUpdateFound(
        with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        newVersion = item.displayVersionString
        notes = (item.itemDescription ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        status = "Version \(newVersion) ist da"
        phase = .offer
        answer = reply
        showWindow(activate: state.userInitiated)
    }

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        status = "Alles aktuell"
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        NSLog("Updater: \(error)")
        status = "Hat nicht geklappt. Später nochmal versuchen."
        phase = .failed(error.localizedDescription)
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expectedBytes = 0
        loadedBytes = 0
    }

    func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) { expectedBytes = length }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        loadedBytes += length
        guard expectedBytes > 0 else { return }
        phase = .working("Wird geladen …", progress: min(Double(loadedBytes) / Double(expectedBytes), 1))
    }

    func showDownloadDidStartExtractingUpdate() { phase = .working("Wird ausgepackt …", progress: nil) }

    func showExtractionReceivedProgress(_ progress: Double) {
        phase = .working("Wird ausgepackt …", progress: progress)
    }

    /// The user already said yes in the offer.
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) { reply(.install) }

    func showInstallingUpdate(
        withApplicationTerminated terminated: Bool, retryTerminatingApplication: @escaping () -> Void
    ) {
        phase = .working("Wird installiert …", progress: nil)
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        acknowledgement()
    }

    func showUpdateInFocus() { showWindow(activate: true) }

    func dismissUpdateInstallation() {
        // An error stays visible until it is read.
        if case .failed = phase { return }
        answer = nil
        closeWindow()
    }

    // The notes are part of the appcast, nothing is downloaded separately.
    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}
}
