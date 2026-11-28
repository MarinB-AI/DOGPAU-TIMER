// DOGPAU — un petit caniche abricot en pixel art qui flotte au-dessus de toutes les fenêtres
// et tient une ardoise-chrono de 60 minutes.
//
// Clic simple  : démarrer / mettre en pause / reprendre
// Double-clic  : remettre le chrono à 60:00 (en attente)
// Triple-clic  : fermer DOGPAU complètement
// Glisser      : déplacer le caniche n'importe où (position mémorisée)
// Clic droit   : menu

import AppKit
import ServiceManagement

// MARK: - Palette (toy poodle abricot)

enum Px: UInt8 {
    case none = 0, outline, edge, furDark, fur, furLight, muzzle
    case black, white, nose, blush, tongue
    case wood, woodLight, slate, slateLight, chalk
}

func rgb(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let palette: [Px: NSColor] = [
    .outline:    rgb(0x4A2414),
    .edge:       rgb(0x93502B),
    .furDark:    rgb(0xB36C40),
    .fur:        rgb(0xD08A55),
    .furLight:   rgb(0xE8AD78),
    .muzzle:     rgb(0xF1C597),
    .black:      rgb(0x1A0F0B),
    .white:      rgb(0xFFFFFF),
    .nose:       rgb(0x5A4A48),
    .blush:      rgb(0xEC9A86),
    .tongue:     rgb(0xF0708A),
    .wood:       rgb(0x8C5428),
    .woodLight:  rgb(0xB57A43),
    .slate:      rgb(0x2B3A35),
    .slateLight: rgb(0x3A4B45),
    .chalk:      rgb(0xF3F4EA),
]

// MARK: - Pixel art generator

let GW = 34   // grid width (symmetry axis at x = 17)
let GH = 44   // grid height (1 row of headroom for the hop)

struct Pose {
    var tailUp = false
    var blink = false
    var happy = false
    var hop = false
    var headOnly = false
    var text: String? = "60:00"
}

final class Grid {
    var cells = [Px](repeating: .none, count: GW * GH)
    subscript(x: Int, y: Int) -> Px {
        get { (x >= 0 && y >= 0 && x < GW && y < GH) ? cells[y * GW + x] : .none }
        set { if x >= 0 && y >= 0 && x < GW && y < GH { cells[y * GW + x] = newValue } }
    }

    /// Paint a curly, bumpy-edged fur ball. Where it meets an earlier shape the border
    /// gets a darker edge so ears / head / body stay readable.
    func fur(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double,
             base: Px = .fur, bump: Double = 0.08, lobes: Double = 9, phase: Double = 0, edge: Bool = true) {
        func inside(_ x: Int, _ y: Int) -> Bool {
            let dx = (Double(x) + 0.5 - cx) / rx, dy = (Double(y) + 0.5 - cy) / ry
            // mirror the angle so left/right shapes stay symmetric
            let a = atan2(dy, abs(dx))
            let r = 1 + bump * sin(lobes * a + phase)
            return dx * dx + dy * dy <= r * r
        }
        var mask: [(Int, Int)] = []
        for y in 0..<GH { for x in 0..<GW where inside(x, y) { mask.append((x, y)) } }
        for (x, y) in mask {
            let nx = (Double(x) + 0.5 - cx) / rx, ny = (Double(y) + 0.5 - cy) / ry
            let s = nx * 0.45 + ny * 0.9
            var c: Px = base
            if base == .fur {
                if s < -0.6 { c = .furLight } else if s > 0.55 { c = .furDark }
                // curls: little light/dark crescents scattered through the coat
                let mx = x < 17 ? 33 - x : x          // symmetric pattern
                let h = (mx * 7 + y * 11) % 13
                if h == 0 { c = .furDark }
                else if h == 1 { c = s < 0.3 ? .furLight : .fur }
                else if h == 6 && s > -0.2 { c = .furDark }
            } else if base == .muzzle {
                if s > 0.6 { c = .furLight }
            }
            let n = [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)].filter { !inside($0.0, $0.1) }
            if edge, !n.isEmpty, n.contains(where: { self[$0.0, $0.1] != .none }) { c = .edge }
            self[x, y] = c
        }
    }

    func rect(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: Px) {
        for y in y0...y1 { for x in x0...x1 { self[x, y] = c } }
    }

    func outline() {
        let snap = cells
        func filled(_ x: Int, _ y: Int) -> Bool {
            (x >= 0 && y >= 0 && x < GW && y < GH) && snap[y * GW + x] != .none
        }
        for y in 0..<GH { for x in 0..<GW where !filled(x, y) {
            if filled(x - 1, y) || filled(x + 1, y) || filled(x, y - 1) || filled(x, y + 1) {
                self[x, y] = .outline
            }
        } }
    }
}

let font: [Character: [String]] = [
    "0": ["111", "101", "101", "101", "111"],
    "1": ["010", "110", "010", "010", "111"],
    "2": ["111", "001", "111", "100", "111"],
    "3": ["111", "001", "111", "001", "111"],
    "4": ["101", "101", "111", "001", "001"],
    "5": ["111", "100", "111", "001", "111"],
    "6": ["111", "100", "111", "101", "111"],
    "7": ["111", "001", "001", "010", "010"],
    "8": ["111", "101", "111", "101", "111"],
    "9": ["111", "101", "111", "001", "111"],
    ":": ["0", "1", "0", "1", "0"],
]

func buildDog(_ p: Pose) -> Grid {
    let g = Grid()
    let oy = p.hop ? 0.0 : 1.0
    let o = Int(oy)
    let cx = 17.0

    if !p.headOnly {
        // tail, body, feet
        g.fur(30.6, (p.tailUp ? 26.5 : 29.5) + oy, 2.3, 2.3, bump: 0.12, lobes: 6)
        g.fur(cx, 31 + oy, 10, 9, bump: 0.05, lobes: 11)
        g.fur(11.6, 39.4 + oy, 3.3, 2.0, bump: 0.06, lobes: 5)
        g.fur(22.4, 39.4 + oy, 3.3, 2.0, bump: 0.06, lobes: 5)
    }
    // big round fluffy head, then long curly ears framing it
    g.fur(cx, 12.3 + oy, 9.2, 9.0, bump: 0.035, lobes: 12, phase: 0)
    g.fur(8.2, 17.0 + oy, 3.6, 7.6, bump: 0.10, lobes: 8)
    g.fur(25.8, 17.0 + oy, 3.6, 7.6, bump: 0.10, lobes: 8)
    // soft lighter muzzle
    g.fur(cx, 17.6 + oy, 4.0, 3.0, base: .muzzle, bump: 0.0, lobes: 6, edge: false)

    // curly fringe above the eyes
    for (x, y) in [(12, 10), (14, 9), (19, 9), (21, 10), (13, 11), (20, 11), (16, 8), (17, 8)] {
        g[x, y + o] = .furDark
    }
    for (x, y) in [(13, 9), (20, 9), (15, 10), (18, 10)] { g[x, y + o] = .furLight }

    // eyes
    let L = [12, 13], R = [20, 21]
    if p.happy {                       // ^ ^
        for (x, y) in [(11, 14), (12, 13), (13, 13), (14, 14), (19, 14), (20, 13), (21, 13), (22, 14)] {
            g[x, y + o] = .black
        }
    } else if p.blink {                // - -
        for x in L + R { g[x, 14 + o] = .black }
    } else {
        for x in L + R { for y in 13...14 { g[x, y + o] = .black } }
        g[12, 13 + o] = .white; g[20, 13 + o] = .white
    }
    // blush
    g[10, 16 + o] = .blush; g[23, 16 + o] = .blush

    // nose (rounded, with a little shine) + mouth
    for x in 15...18 { g[x, 16 + o] = .black }
    g[16, 17 + o] = .black; g[17, 17 + o] = .black
    g[16, 16 + o] = .nose
    g[16, 18 + o] = .edge; g[17, 18 + o] = .edge
    g[15, 19 + o] = .edge; g[18, 19 + o] = .edge
    if p.happy { g[16, 19 + o] = .tongue; g[17, 19 + o] = .tongue; g[16, 20 + o] = .tongue; g[17, 20 + o] = .tongue }

    if !p.headOnly {
        // slate (ardoise)
        let sy = 23 + o
        g.rect(5, sy, 28, sy + 10, .wood)
        g.rect(5, sy, 28, sy, .woodLight)
        g.rect(6, sy + 1, 27, sy + 9, .slate)
        for (x, y) in [(7, 2), (8, 2), (26, 8), (25, 8), (7, 8)] { g[x, sy + y] = .slateLight }
        // fluffy paws holding the slate from below
        g.fur(7.2, Double(sy) + 9.6, 2.3, 1.8, bump: 0.08, lobes: 5)
        g.fur(26.8, Double(sy) + 9.6, 2.3, 1.8, bump: 0.08, lobes: 5)

        if let t = p.text {
            var x = 9
            for ch in t {
                guard let glyph = font[ch] else { x += 4; continue }
                for (row, line) in glyph.enumerated() {
                    for (col, bit) in line.enumerated() where bit == "1" { g[x + col, sy + 3 + row] = .chalk }
                }
                x += glyph[0].count + 1
            }
        }
    }

    g.outline()
    return g
}

func drawGrid(_ g: Grid, scale: CGFloat, in ctx: CGContext, flippedHeight: CGFloat? = nil,
              offset: CGPoint = .zero, cropTop: Int = 0) {
    ctx.setShouldAntialias(false)
    for y in 0..<GH { for x in 0..<GW {
        let c = g[x, y]
        guard c != .none, let col = palette[c] else { continue }
        ctx.setFillColor(col.cgColor)
        let yy = CGFloat(y - cropTop)
        let py = flippedHeight.map { $0 - (yy + 1) * scale } ?? yy * scale
        ctx.fill(CGRect(x: offset.x + CGFloat(x) * scale, y: offset.y + py, width: scale, height: scale))
    } }
}

// MARK: - Mémoire
// Rangée dans ~/Library/Application Support/DOGPAU/memoire.json : l'endroit prévu par macOS
// pour les données d'une app. Aucune demande d'autorisation (contrairement au Bureau).

final class Store {
    static let shared = Store()
    private var values: [String: Any] = [:]
    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DOGPAU", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("memoire.json")
    }()

    init() {
        if let data = try? Data(contentsOf: url),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { values = obj }
    }

    private func write() {
        guard let data = try? JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted]) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func object(forKey k: String) -> Any? { values[k] }
    func string(forKey k: String) -> String? { values[k] as? String }
    func double(forKey k: String) -> Double { (values[k] as? NSNumber)?.doubleValue ?? 0 }
    func set(_ v: Any, forKey k: String) { values[k] = v; write() }
    func clear() { values = [:]; write() }
}

// MARK: - Timer model

enum RunState: String { case idle, running, paused, finished }

final class Countdown {
    static let total: TimeInterval = 60 * 60
    private let d = Store.shared
    var state: RunState = .idle
    var endDate = Date()
    var remainingWhenPaused: TimeInterval = Countdown.total

    init() {
        state = RunState(rawValue: d.string(forKey: "state") ?? "") ?? .idle
        endDate = Date(timeIntervalSince1970: d.double(forKey: "endDate"))
        let r = d.double(forKey: "remaining")
        remainingWhenPaused = r > 0 ? r : Countdown.total
        if state == .running && endDate <= Date() { state = .finished }
    }

    var remaining: TimeInterval {
        switch state {
        case .idle: return Countdown.total
        case .paused: return remainingWhenPaused
        case .running: return max(0, endDate.timeIntervalSinceNow)
        case .finished: return 0
        }
    }

    func singleClick() {
        switch state {
        case .idle: endDate = Date().addingTimeInterval(Countdown.total); state = .running
        case .running: remainingWhenPaused = remaining; state = .paused
        case .paused: endDate = Date().addingTimeInterval(remainingWhenPaused); state = .running
        case .finished: state = .idle
        }
        save()
    }

    func reset() { state = .idle; remainingWhenPaused = Countdown.total; save() }

    /// Returns true when the countdown just reached zero.
    func tick() -> Bool {
        if state == .running && remaining <= 0 { state = .finished; save(); return true }
        return false
    }

    func save() {
        d.set(state.rawValue, forKey: "state")
        d.set(endDate.timeIntervalSince1970, forKey: "endDate")
        d.set(remainingWhenPaused, forKey: "remaining")
    }

    var label: String {
        let s = Int(ceil(remaining))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - Curseur en arrière-plan
// macOS ignore normalement les changements de curseur d'une app qui n'est pas au premier plan.
// DOGPAU ne passe jamais au premier plan : on active donc la propriété système qui l'autorise.

func enableBackgroundCursor() {
    let h = dlopen(nil, RTLD_NOW)
    guard let c = dlsym(h, "_CGSDefaultConnection"), let s = dlsym(h, "CGSSetConnectionProperty") else {
        return
    }
    typealias ConnFn = @convention(c) () -> Int32
    typealias SetFn = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    let conn = unsafeBitCast(c, to: ConnFn.self)()
    _ = unsafeBitCast(s, to: SetFn.self)(conn, conn, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
}

// MARK: - View

let SCALE: CGFloat = 3

final class DogView: NSView {
    let model = Countdown()
    var frameCount = 0
    var lastClick: Date?
    var pendingSingle: DispatchWorkItem?
    var celebrateUntil = Date.distantPast
    var menuProvider: (() -> NSMenu)?
    var onMoved: (() -> Void)?
    var onTripleClick: (() -> Void)?
    var clickCount = 0
    var swallowNextClick = false

    // drag state
    var downMouse = NSPoint.zero
    var downOrigin = NSPoint.zero
    var dragging = false
    var pressed = false
    var lastGrid: Grid?
    var tracking: NSTrackingArea?
    var cursorShown: NSCursor?

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        updateTooltip()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        // Suivi de la souris 60 fois/s : ne dépend pas des événements de survol,
        // que macOS n'envoie pas toujours à une fenêtre flottante d'arrière-plan.
        let c = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.pollCursor() }
        RunLoop.main.add(c, forMode: .common)
    }
    required init?(coder: NSCoder) { fatalError() }

    func tick() {
        frameCount += 1
        if model.tick() { celebrateUntil = .distantFuture }   // il sautille jusqu'au prochain clic
        needsDisplay = true
    }

    var pose: Pose {
        var p = Pose()
        let f = frameCount
        p.blink = (f % 20 == 0)
        switch model.state {
        case .idle:
            p.text = "60:00"
        case .running:
            p.text = model.label
            p.tailUp = (f / 2) % 2 == 0
        case .paused:
            p.text = (f / 2) % 2 == 0 ? model.label : nil
        case .finished:
            p.text = (f / 2) % 2 == 0 ? "00:00" : nil
            p.happy = true
            p.tailUp = f % 2 == 0
            if Date() < celebrateUntil { p.hop = f % 2 == 0 }
        }
        if pressed && !dragging { p.blink = true }          // petit clin d'œil au clic
        if dragging { p.happy = true; p.tailUp = f % 2 == 0 }
        return p
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        let g = buildDog(pose)
        lastGrid = g
        drawGrid(g, scale: SCALE, in: ctx)
    }

    // MARK: Cursor — main ouverte au survol, main qui clique à l'appui, main fermée en glissant.
    // Tracking « activeAlways » : marche même quand une autre app est au premier plan.

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: .zero,
                               options: [.activeAlways, .inVisibleRect, .mouseMoved,
                                         .mouseEnteredAndExited, .cursorUpdate],
                               owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }

    /// Hitbox au pixel près : vrai seulement sur un pixel dessiné du caniche.
    func isOnDog(_ p: NSPoint) -> Bool {
        let g = lastGrid ?? buildDog(pose)
        let x = Int(floor(p.x / SCALE)), y = Int(floor(p.y / SCALE))
        return g[x, y] != .none
    }

    func cursorFor(_ event: NSEvent) -> NSCursor {
        if dragging { return .closedHand }
        if pressed { return .pointingHand }
        return isOnDog(convert(event.locationInWindow, from: nil)) ? .openHand : .arrow
    }

    func refreshCursor(_ event: NSEvent) { cursorFor(event).set() }

    func pollCursor() {
        guard let w = window else { return }
        let m = NSEvent.mouseLocation
        var want: NSCursor?
        if dragging { want = .closedHand }
        else if pressed { want = .pointingHand }
        else if w.frame.contains(m), isOnDog(convert(w.convertPoint(fromScreen: m), from: nil)) { want = .openHand }
        if let c = want {
            c.set()
            cursorShown = c
        } else if cursorShown != nil {
            NSCursor.arrow.set(); cursorShown = nil
        }
    }

    override func cursorUpdate(with event: NSEvent) { refreshCursor(event) }
    override func mouseMoved(with event: NSEvent) { refreshCursor(event) }
    override func mouseEntered(with event: NSEvent) { refreshCursor(event) }
    override func mouseExited(with event: NSEvent) { if !pressed { NSCursor.arrow.set() } }

    // Press → drag if the mouse moves more than a few points, otherwise it's a click.
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { showMenu(event); return }
        guard isOnDog(convert(event.locationInWindow, from: nil)) else { return }
        if model.state == .finished {
            // Fin des 60 min : ce clic remet 60:00 SANS relancer. Le clic suivant relance.
            celebrateUntil = .distantPast
            model.reset(); afterChange()
            swallowNextClick = true
        }
        downMouse = NSEvent.mouseLocation
        downOrigin = window?.frame.origin ?? .zero
        dragging = false
        pressed = true
        NSCursor.pointingHand.set()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard pressed, let w = window else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - downMouse.x, dy = now.y - downMouse.y
        if !dragging && hypot(dx, dy) < 4 { return }
        if !dragging { dragging = true; needsDisplay = true }
        NSCursor.closedHand.set()
        w.setFrameOrigin(NSPoint(x: downOrigin.x + dx, y: downOrigin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { return }
        guard pressed else { return }
        pressed = false
        needsDisplay = true
        if dragging {
            dragging = false
            onMoved?()
        } else if swallowNextClick {
            swallowNextClick = false
        } else {
            handleClick()
        }
        refreshCursor(event)   // retour à la main ouverte si on est toujours sur le caniche
    }

    /// Own single/double detection so a double click never also toggles.
    /// Compte les clics rapprochés, puis agit une fois la série terminée :
    /// 1 clic = démarrer/pause, 2 clics = remise à zéro, 3 clics = fermer DOGPAU complètement.
    func handleClick() {
        let now = Date()
        if let last = lastClick, now.timeIntervalSince(last) < 0.32 { clickCount += 1 } else { clickCount = 1 }
        lastClick = now
        pendingSingle?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let n = self.clickCount
            self.pendingSingle = nil; self.clickCount = 0; self.lastClick = nil
            switch n {
            case 1: self.model.singleClick(); self.afterChange()
            case 2: self.model.reset(); self.afterChange()
            default: self.onTripleClick?()
            }
        }
        pendingSingle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32, execute: work)
    }

    override func rightMouseDown(with event: NSEvent) { showMenu(event) }

    func showMenu(_ event: NSEvent) {
        guard let m = menuProvider?() else { return }
        NSMenu.popUpContextMenu(m, with: event, for: self)
    }

    func afterChange() {
        if model.state != .finished { celebrateUntil = .distantPast }
        updateTooltip(); needsDisplay = true
    }

    func updateTooltip() {
        let action: String
        switch model.state {
        case .idle: action = "Clic : lancer 60 minutes"
        case .running: action = "Clic : pause"
        case .paused: action = "Clic : reprendre"
        case .finished: action = "Clic : revenir à 60:00"
        }
        toolTip = "DOGPAU — \(action)\nDouble-clic : remettre à zéro\nTriple-clic : fermer DOGPAU\nGlisser : déplacer\nClic droit : menu"
    }

}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: NSPanel!
    var dog: DogView!
    let d = Store.shared

    func applicationDidFinishLaunching(_ n: Notification) {
        enableBackgroundCursor()
        let size = NSSize(width: CGFloat(GW) * SCALE, height: CGFloat(GH) * SCALE)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        dog = DogView(frame: NSRect(origin: .zero, size: size))
        dog.menuProvider = { [weak self] in self?.makeMenu() ?? NSMenu() }
        dog.onMoved = { [weak self] in self?.savePosition() }
        dog.onTripleClick = { [weak self] in self?.quit() }
        panel.contentView = dog
        restorePosition()
        panel.orderFrontRegardless()

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.panel.orderFrontRegardless()
        }
    }

    /// Default spot: glued to the right edge of the main screen, vertically centred.
    func defaultOrigin() -> NSPoint {
        let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        let s = panel.frame.size
        return NSPoint(x: vf.maxX - s.width, y: (vf.midY - s.height / 2).rounded())
    }

    func isVisibleSomewhere(_ origin: NSPoint) -> Bool {
        let r = NSRect(origin: origin, size: panel.frame.size).insetBy(dx: 20, dy: 20)
        return NSScreen.screens.contains { $0.frame.intersects(r) }
    }

    func restorePosition() {
        if d.object(forKey: "posX") != nil {
            let p = NSPoint(x: d.double(forKey: "posX"), y: d.double(forKey: "posY"))
            if isVisibleSomewhere(p) { panel.setFrameOrigin(p); return }
        }
        panel.setFrameOrigin(defaultOrigin())
    }

    func savePosition() {
        if !isVisibleSomewhere(panel.frame.origin) { panel.setFrameOrigin(defaultOrigin()) }
        d.set(panel.frame.origin.x, forKey: "posX")
        d.set(panel.frame.origin.y, forKey: "posY")
    }

    @objc func screensChanged() {
        if !isVisibleSomewhere(panel.frame.origin) { panel.setFrameOrigin(defaultOrigin()) }
    }

    func makeMenu() -> NSMenu {
        let m = NSMenu()
        let toggleTitle: String
        switch dog.model.state {
        case .idle: toggleTitle = "Lancer 60 minutes"
        case .running: toggleTitle = "Pause"
        case .paused: toggleTitle = "Reprendre"
        case .finished: toggleTitle = "Revenir à 60:00"
        }
        m.addItem(withTitle: toggleTitle, action: #selector(toggle), keyEquivalent: "").target = self
        m.addItem(withTitle: "Remettre à zéro", action: #selector(reset), keyEquivalent: "").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "Ramener au bord droit", action: #selector(backHome), keyEquivalent: "").target = self
        let login = m.addItem(withTitle: "Lancer DOGPAU au démarrage du Mac", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        m.addItem(.separator())
        m.addItem(withTitle: "Quitter DOGPAU", action: #selector(quit), keyEquivalent: "").target = self
        return m
    }

    @objc func toggle() { dog.model.singleClick(); dog.afterChange() }
    @objc func reset() { dog.model.reset(); dog.afterChange() }
    @objc func backHome() { panel.setFrameOrigin(defaultOrigin()); savePosition() }
    /// Ferme DOGPAU complètement : le programme s'arrête et ne se relance plus tout seul
    /// au démarrage du Mac. Relancer = double-clic sur DOGPAU.app.
    @objc func quit() {
        if SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() }
        panel.orderOut(nil)
        NSApp.terminate(nil)
    }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert()
            a.messageText = "Impossible de changer le lancement au démarrage"
            a.informativeText = "Ajoute DOGPAU à la main dans Réglages Système → Général → Ouverture.\n\n\(error.localizedDescription)"
            NSApp.activate(ignoringOtherApps: true)
            a.runModal()
        }
    }
}

// MARK: - Icône (utilisée par build.sh)

func pngData(_ ctx: CGContext) -> Data {
    NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

func makeContext(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

/// App icon: the pixel poodle head on a soft cream rounded square (macOS icon grid).
func exportIcon(to path: String) {
    let g = buildDog(Pose(headOnly: true))
    var minX = GW, maxX = 0, minY = GH, maxY = 0
    for y in 0..<GH { for x in 0..<GW where g[x, y] != .none {
        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
    } }
    let S = 1024
    let ctx = makeContext(S, S)
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let path0 = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.addPath(path0); ctx.clip()
    let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                          colors: [rgb(0xFFF6EC).cgColor, rgb(0xF9DCC4).cgColor] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    ctx.restoreGState()
    let bw = maxX - minX + 1, bh = maxY - minY + 1
    let px = floor(640 / CGFloat(max(bw, bh)))
    let ox = (CGFloat(S) - CGFloat(bw) * px) / 2 - CGFloat(minX) * px
    let artH = CGFloat(bh) * px
    let oy = (CGFloat(S) - artH) / 2
    drawGrid(g, scale: px, in: ctx, flippedHeight: artH, offset: CGPoint(x: ox, y: oy), cropTop: minY)
    try? pngData(ctx).write(to: URL(fileURLWithPath: path))
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
    exportIcon(to: args[i + 1])
    exit(0)
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
