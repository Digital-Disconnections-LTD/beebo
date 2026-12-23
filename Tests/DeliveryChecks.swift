import AppKit

@main
struct DeliveryChecks {
    @MainActor private final class Fake {
        var current: PasteDelivery.Target?
        var permitted = true
        var secure = false
        var held = false
        var canPrepare = true
        var duringPreparation: (() -> Void)?
        var checkPermission: (() -> Void)?
        var posts = [pid_t]()
    }

    @MainActor
    static func main() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let notifications = NotificationCenter()
        let origin = PasteDelivery.Target(pid: 101, identity: NSObject())
        let fake = Fake()
        fake.current = origin
        let delivery = PasteDelivery(pasteboard: board, environment: .init(
            notifications: notifications,
            frontmost: { fake.current },
            permitted: { fake.checkPermission?(); return fake.permitted },
            secure: { fake.secure },
            modifiersHeld: { fake.held },
            preparePaste: { pid in
                fake.duringPreparation?()
                guard fake.canPrepare else { return nil }
                return { fake.posts.append(pid) }
            }
        ))
        func replace() {
            board.clearContents()
            precondition(board.setString("fixture", forType: .string))
        }
        func blocked(_ reason: String) {
            let count = board.changeCount
            precondition(delivery.deliver("sample") == reason + " · Saved in Beebo")
            precondition(board.changeCount == count && fake.posts.isEmpty)
        }
        replace()
        blocked("No target app")
        delivery.begin()
        delivery.cancel()
        blocked("No target app")
        fake.current = nil
        delivery.begin()
        fake.current = origin
        blocked("No target app")
        delivery.begin()
        fake.current = .init(pid: origin.pid, identity: NSObject())
        blocked("App changed")
        fake.current = origin
        for name in [NSWorkspace.didDeactivateApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.willSleepNotification] {
            delivery.begin()
            notifications.post(name: name, object: nil)
            blocked("App changed")
        }
        fake.secure = true
        delivery.begin()
        fake.secure = false
        blocked("Secure input")
        delivery.begin()
        fake.secure = true
        blocked("Secure input")
        fake.secure = false
        fake.permitted = false
        delivery.begin()
        fake.permitted = true
        blocked("Paste access unavailable")
        delivery.begin()
        fake.permitted = false
        blocked("Paste access unavailable")
        fake.permitted = true
        delivery.begin()
        fake.held = true
        blocked("Modifier held")
        fake.held = false
        delivery.begin()
        fake.canPrepare = false
        blocked("Paste unavailable")
        fake.canPrepare = true

        delivery.begin()
        replace()
        blocked("Clipboard changed")
        delivery.begin()
        fake.duringPreparation = { replace() }
        precondition(delivery.deliver("sample").hasPrefix("Clipboard changed"))
        precondition(board.string(forType: .string) == "fixture" && fake.posts.isEmpty)
        fake.duringPreparation = nil
        delivery.begin()
        let before = board.changeCount
        fake.checkPermission = { if board.changeCount != before { replace() } }
        precondition(delivery.deliver("sample").hasPrefix("Clipboard changed"))
        precondition(board.string(forType: .string) == "fixture" && fake.posts.isEmpty)
        fake.checkPermission = nil

        delivery.begin()
        precondition(delivery.deliver(" \n") == "No speech" && fake.posts.isEmpty)
        fake.held = true
        delivery.begin()
        fake.held = false
        precondition(delivery.deliver("¡Hola!") == "Paste requested")
        precondition(board.string(forType: .string) == "¡Hola!")
        precondition(delivery.deliver("again").hasSuffix("Saved in Beebo"))
        precondition(board.string(forType: .string) == "¡Hola!" && fake.posts == [origin.pid])
        print("Delivery checks passed with simulated events and an isolated pasteboard")
    }
}
