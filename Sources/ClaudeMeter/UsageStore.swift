import Foundation
import Combine

@MainActor
final class UsageStore: ObservableObject {
    @Published var account: AccountSnapshot?
    @Published var accountError: String?
    @Published var local: LocalSnapshot?
    @Published var isRefreshing = false

    private var accountTimer: Timer?
    private var localTimer: Timer?

    /// The usage endpoint is rate limited, so poll it gently; local logs are cheap.
    private let accountInterval: TimeInterval = 5 * 60
    private let localInterval: TimeInterval = 60

    func start() {
        refresh()
        accountTimer = Timer.scheduledTimer(withTimeInterval: accountInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refreshAccount() }
        }
        localTimer = Timer.scheduledTimer(withTimeInterval: localInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refreshLocal() }
        }
    }

    func refresh() {
        Task {
            isRefreshing = true
            async let a: Void = refreshAccount()
            async let l: Void = refreshLocal()
            _ = await (a, l)
            isRefreshing = false
        }
    }

    func refreshAccount() async {
        do {
            account = try await AccountUsage.fetch()
            accountError = nil
        } catch {
            accountError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func refreshLocal() async {
        local = await Task.detached(priority: .utility) { LocalStats.compute() }.value
    }

    /// The most constrained window, for the menu bar.
    var headline: UsageLimit? {
        account?.limits.max { $0.utilization < $1.utilization }
    }
}
