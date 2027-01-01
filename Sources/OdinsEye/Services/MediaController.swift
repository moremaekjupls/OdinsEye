import AppKit
import os

private let favLog = Logger(subsystem: "com.moremaekjupls.odinseye", category: "lockscreen")

/// Now Playing for whatever the system is playing — browser tabs included.
///
/// Primary source is `NowPlayingFeed`, which reaches MediaRemote through a
/// helper hosted by `/usr/bin/perl`. If that route ever closes, the controller
/// falls back to scripting Apple Music and Spotify directly.
@MainActor
final class MediaController: ObservableObject {
    struct Track: Equatable {
        var title: String
        var artist: String
        var album: String
        var key: String
    }

    @Published private(set) var track: Track? {
        didSet { if track?.key != oldValue?.key { refreshFavorite() } }
    }
    /// Какое приложение играет: от этого зависит, умеет ли оно «избранное».
    private(set) var sourceBundleID: String? {
        didSet { if sourceBundleID != oldValue { refreshFavorite() } }
    }
    @Published private(set) var isFavorite = false
    /// Сердце есть только у Apple Music, см. `PlayerBridge.isFavorite`.
    var canFavorite: Bool { track != nil && sourceBundleID == PlayerApp.music.bundleID }
    @Published private(set) var artwork: NSImage? {
        didSet { accent = artwork.flatMap(ArtworkColor.dominant(of:)) }
    }
    /// Главный цвет обложки; nil без обложки или у чёрно-белой.
    @Published private(set) var accent: NSColor?
    @Published private(set) var isPlaying = false
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var position: TimeInterval = 0
    @Published private(set) var sourceName: String?
    /// Whether the player accepts skipping at all. A browser tab playing one
    /// video registers no handler for it — the command leaves and nothing
    /// happens — so the buttons go dim rather than dead, the way the system's
    /// own Now Playing widget dims them for the same session. True until told
    /// otherwise: the scripted fallback below drives Music and Spotify, and
    /// both skip fine.
    @Published private(set) var canSkip = true

    /// Переключатель «Пауза музыки при видео».
    var pausesForOtherSources = ConfigStore.shared.pauseMusicForVideo
    /// Заменяется в тестах, чтобы не трогать настоящий плеер.
    var pausePlayer: (PlayerApp) -> Void = { PlayerBridge.pause($0) }
    private var pauseRule = PauseForOtherSources()

    private let feed = NowPlayingFeed()
    private var feedAvailable = true

    private var activeApp: PlayerApp?
    private var artworkKey: String?
    private var anchor: (position: TimeInterval, at: Date)?
    /// Where we asked the player to jump, and when — see `apply`.
    private var pendingSeek: (target: TimeInterval, at: Date)?
    /// Play or pause just asked for, and when — see `apply`. The same problem
    /// as a seek: the player takes a moment to act, and a report taken in that
    /// moment still says the old state. Accepted, it flipped the button back
    /// for a beat and then forward again.
    private var pendingPlayback: (playing: Bool, at: Date)?
    private static let playbackGrace: TimeInterval = 2
    private var ticker: Timer?
    private var observers: [Any] = []
    /// Whether the panel is open — the ticker below runs only then.
    private var isActive = false

    // MARK: - Lifecycle

    func start() {
        feed.onUpdate = { [weak self] snapshot in self?.apply(snapshot) }
        feed.onIntent = { [weak self] playing in self?.expect(playing: playing) }
        feed.onUnavailable = { [weak self] in self?.switchToScriptingFallback() }
        feed.start()
    }

    func stop() {
        feed.stop()
        observers.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        observers.removeAll()
        ticker?.invalidate()
        ticker = nil
    }

    /// Panel visibility. The position ticker hangs off this: it exists to move
    /// a bar, and a bar in a collapsed panel is painted for nobody — at four
    /// wake-ups a second for as long as anything plays. The position itself is
    /// never lost, because the anchor records where it stood and when: opening
    /// computes it from there instantly, and the feed's fresh answer corrects
    /// whatever drifted a beat later.
    func setActive(_ active: Bool) {
        isActive = active
        updateTicker()
        guard active else { return }
        tick()
        if feedAvailable {
            feed.refresh()
        } else {
            refreshFromPlayers()
        }
    }

    // MARK: - Transport

    func togglePlayPause() {
        // Optimistic flip so the button feels instant. The helper then says
        // what it actually decided (`expect`), and the feed confirms it.
        expect(playing: !isPlaying)
        // Which of the two it is, the helper decides from the system's own
        // state: the one kept here can be stale, and a stale "paused" sent
        // Play to a playing player — nothing paused.
        if feedAvailable {
            feed.togglePlayback()
        } else if let activeApp {
            PlayerBridge.playPause(activeApp)
        } else {
            PlayerBridge.postMediaKey(PlayerBridge.MediaKey.playPause.rawValue)
        }
    }

    func next() {
        dispatch(feed: .next, script: { PlayerBridge.next($0) }, key: .next)
    }

    func previous() {
        dispatch(feed: .previous, script: { PlayerBridge.previous($0) }, key: .previous)
    }

    func toggleFavorite() {
        guard canFavorite else { return }
        let target = !isFavorite
        isFavorite = target
        PlayerBridge.setFavorite(.music, target)
        // Сверяемся с плеером: если он не принял, сердце вернётся.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            MainActor.assumeIsolated { self?.refreshFavorite() }
        }
    }

    private func refreshFavorite() {
        guard canFavorite else { isFavorite = false; return }
        PlayerBridge.isFavorite(.music) { [weak self] value in
            if let value { self?.isFavorite = value; favLog.notice("favorite re-check: \(value, privacy: .public)") }
        }
    }

    func seek(to seconds: TimeInterval) {
        guard duration > 0 else { return }
        let clamped = min(max(0, seconds), duration)
        setAnchor(clamped)
        pendingSeek = (clamped, Date())
        if feedAvailable {
            feed.seek(to: clamped)
        } else if let activeApp {
            PlayerBridge.seek(activeApp, to: clamped)
        }
    }

    /// Shows `playing` now and holds it against stale reports until the
    /// player agrees or the grace runs out.
    private func expect(playing: Bool) {
        pendingPlayback = (playing, Date())
        guard isPlaying != playing else { return }
        isPlaying = playing
        setAnchor(position)
        updateTicker()
    }

    private func dispatch(
        feed command: NowPlayingFeed.Command,
        script: (PlayerApp) -> Void,
        key: PlayerBridge.MediaKey
    ) {
        if feedAvailable {
            feed.send(command)
        } else if let activeApp {
            script(activeApp)
        } else {
            PlayerBridge.postMediaKey(key.rawValue)
        }
    }

    // MARK: - Feed

    /// Подставной трек для E2E и снимков: настоящий плеер его не перебивает.
    private var staged = false

    /// Ставит подставной трек (снимки E2E, где ничего не играет). Только на
    /// временных данных, как и весь E2E.
    func stageForE2E(
        title: String, artist: String, artwork: NSImage, duration: TimeInterval, position: TimeInterval,
        playing: Bool = false
    ) {
        guard ProcessInfo.processInfo.environment["ODINSEYE_SUPPORT_DIR"] != nil else { return }
        staged = true
        track = Track(title: title, artist: artist, album: "", key: "e2e|\(title)")
        self.artwork = artwork
        self.duration = duration
        self.position = position
        anchor = playing ? (position, Date()) : nil
        isPlaying = playing
        canSkip = true
    }

    /// Убирает подставной трек: «ничего не играет» для E2E.
    func clearStageForE2E() {
        guard staged else { return }
        clear()
    }

    func apply(_ snapshot: NowPlayingFeed.Snapshot, now: Date = Date()) {
        guard !staged else { return }
        guard !snapshot.isEmpty else { return clear() }

        // Правило следит за источниками и при выключенном переключателе.
        if let player = pauseRule.playerToPause(
            bundle: snapshot.sourceBundle, pid: snapshot.sourcePID,
            playing: snapshot.isPlaying || snapshot.rate > 0, now: now), pausesForOtherSources {
            NSLog("OdinsEye: pausing \(player.rawValue), another source started")
            pausePlayer(player)
        }
        // Второго отчёта не ждём до следующего опроса (2 с): просим сами.
        if pauseRule.awaitsConfirmation {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                MainActor.assumeIsolated { self?.feed.refresh() }
            }
        }

        let key = "\(snapshot.title)|\(snapshot.artist)|\(snapshot.album)"
        // Another track is another question: an expectation about the old
        // one says nothing about it.
        if track?.key != key { pendingPlayback = nil }
        track = Track(title: snapshot.title, artist: snapshot.artist, album: snapshot.album, key: key)
        let reportedPlaying = snapshot.isPlaying || snapshot.rate > 0
        if let pending = pendingPlayback {
            let agrees = reportedPlaying == pending.playing
            let expired = Date().timeIntervalSince(pending.at) > Self.playbackGrace
            if agrees || expired {
                pendingPlayback = nil
                isPlaying = reportedPlaying
            }
        } else {
            isPlaying = reportedPlaying
        }
        duration = snapshot.duration
        sourceName = snapshot.source
        sourceBundleID = snapshot.sourceBundle
        // Both directions travel together: no player has ever offered one
        // without the other, and two separately dimmed arrows would read as
        // a glitch rather than a limit.
        canSkip = snapshot.offers(.next) && snapshot.offers(.previous)

        let reported = reportedPosition(from: snapshot)

        // A player needs a moment to act on a seek, and until it does it keeps
        // reporting the old position. Accepting that would yank the bar back.
        if let pending = pendingSeek {
            let settled = abs(reported - pending.target) < 2.5
            let expired = Date().timeIntervalSince(pending.at) > 1.5
            if settled || expired {
                pendingSeek = nil
                adopt(reported)
            }
        } else {
            adopt(reported)
        }
        updateTicker()

        if let data = snapshot.artwork {
            artworkKey = key
            decodeArtwork(data, for: key)
        } else if artworkKey != key {
            // Track changed and the payload carried no artwork; the skeleton
            // covers the gap until the system publishes the new cover.
            artworkKey = key
            artwork = nil
        }
    }

    /// JPEG decoding on the main thread is what makes a track change stutter,
    /// so it happens off it and the finished image is handed back.
    private func decodeArtwork(_ data: Data, for key: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let rep = NSBitmapImageRep(data: data), let cgImage = rep.cgImage else { return }
            let image = NSImage(
                cgImage: cgImage,
                size: NSSize(width: rep.pixelsWide, height: rep.pixelsHigh)
            )
            DispatchQueue.main.async { [weak self] in
                guard let self, self.artworkKey == key else { return }
                self.artwork = image
            }
        }
    }

    private func clear() {
        activeApp = nil
        track = nil
        artwork = nil
        artworkKey = nil
        isPlaying = false
        duration = 0
        position = 0
        sourceName = nil
        sourceBundleID = nil
        canSkip = true
        updateTicker()
    }

    // MARK: - Fallback: scriptable players only

    private func switchToScriptingFallback() {
        guard feedAvailable else { return }
        feedAvailable = false
        // Nothing reports supported commands on this route, and the two apps it
        // drives both skip — so the arrows come back rather than staying dim
        // on a state no longer being refreshed.
        canSkip = true
        NSLog("OdinsEye: Now Playing helper unavailable, falling back to Music/Spotify scripting")

        let center = DistributedNotificationCenter.default()
        for app in PlayerApp.allCases {
            observers.append(center.addObserver(
                forName: app.changeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.activeApp = app
                    self?.refreshFromPlayers()
                }
            })
        }
        refreshFromPlayers()
    }

    private func refreshFromPlayers() {
        PlayerBridge.currentState { [weak self] state in
            guard let self, !self.staged else { return }
            guard let state else { return self.clear() }

            self.activeApp = state.app
            self.sourceName = state.app.displayName
            self.sourceBundleID = state.app.bundleID
            self.track = Track(title: state.title, artist: state.artist, album: state.album, key: state.key)
            self.isPlaying = state.isPlaying
            self.duration = state.duration
            self.adopt(state.position)
            self.updateTicker()

            guard self.artworkKey != state.key else { return }
            self.artworkKey = state.key
            self.artwork = nil
            PlayerBridge.artwork(for: state) { [weak self] image in
                guard let self, self.artworkKey == state.key else { return }
                self.artwork = image
            }
        }
    }

    // MARK: - Position

    /// What a report actually says by the time it is read.
    ///
    /// MediaRemote does not keep the elapsed time running. The field is a
    /// reading taken when the session last changed state, and the timestamp
    /// beside it says when — a tab playing for three minutes keeps reporting
    /// the second it started at, and many browsers report a plain zero. Taken
    /// literally, every refresh describes the beginning of the track, and
    /// `adopt` reads the gap as a seek made in the player and obeys it. Which
    /// is exactly what hovering did: open the panel, refresh, bar to zero.
    ///
    /// So the reading is aged by the clock that came with it. A paused session
    /// is left alone — its reading is not moving and there is nothing to add.
    private func reportedPosition(from snapshot: NowPlayingFeed.Snapshot) -> TimeInterval {
        guard snapshot.isPlaying || snapshot.rate > 0, let takenAt = snapshot.takenAt else {
            return snapshot.elapsed
        }
        let since = Date().timeIntervalSince(takenAt)
        // A stamp from the future is not a clock to add to. Trust the reading.
        guard since >= 0 else { return snapshot.elapsed }
        let rate = snapshot.rate > 0 ? snapshot.rate : 1
        let aged = snapshot.elapsed + since * rate
        return snapshot.duration > 0 ? min(aged, snapshot.duration) : aged
    }

    private func setAnchor(_ value: TimeInterval) {
        position = value
        anchor = (value, Date())
    }

    /// Below this a forward correction is pipeline jitter, not movement.
    private let forwardTolerance: TimeInterval = 0.75
    /// A disagreement this large is an event — a seek made in the player
    /// itself, or a track change — not a discrepancy to be smoothed over.
    private let seekThreshold: TimeInterval = 2

    /// Takes a position reported by the player, without letting the report undo
    /// what has already been shown.
    ///
    /// Every reading arrives late: the helper, the pipe and the parse sit
    /// between the player's clock and ours, so a report is normally a little
    /// *behind* the bar. Accepting it moves the bar backwards — and backwards
    /// is the one direction anybody notices, because time does not do it. So
    /// the two directions get different rules rather than one shared tolerance:
    /// backwards only for something big enough to be a real event, forwards for
    /// anything past the jitter. Left alone, the bar keeps its own count, which
    /// runs at exactly the speed the music does.
    private func adopt(_ reported: TimeInterval) {
        var value = max(0, reported)
        if duration > 0 { value = min(value, duration) }
        let delta = value - position

        if delta >= forwardTolerance || delta <= -seekThreshold {
            position = value
            anchor = (value, Date())
        } else {
            // Keep what is on screen and re-base the clock under it, so the
            // ignored difference cannot accumulate into the next comparison.
            anchor = (position, Date())
        }
    }

    private func updateTicker() {
        ticker?.invalidate()
        ticker = nil
        guard isPlaying, isActive else { return }
        // Four times a second: the bar advances in sub-pixel steps, so it reads
        // as smooth without any animation smoothing the seek away with it.
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    /// Позиция прямо сейчас, не дожидаясь тиков: у фонового приложения без
    /// окон таймер опаздывает, а экрану блокировки нужна точная позиция.
    func livePosition() -> TimeInterval {
        guard let anchor, isPlaying else { return position }
        let value = anchor.position + Date().timeIntervalSince(anchor.at)
        return duration > 0 ? min(value, duration) : value
    }

    private func tick() {
        guard let anchor, isPlaying else { return }
        let value = anchor.position + Date().timeIntervalSince(anchor.at)
        position = duration > 0 ? min(value, duration) : value
    }
}
