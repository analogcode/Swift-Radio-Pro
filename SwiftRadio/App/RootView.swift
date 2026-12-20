//
//  RootView.swift
//  Swift Radio
//
//  Created by Fethi El Hassasna on 2026-09-07.
//
//  SPDX-License-Identifier: MIT
//  See LICENSE in the repository root.
//

import LNPopupUI
import SwiftRadioCore
import SwiftUI

extension EnvironmentValues {
    /// Xcode 26 and the original iOS 27 SDK predate vertical toolbars.
    var playerActionEdge: HorizontalEdge? {
        #if compiler(>=6.4.4)
        if #available(iOS 27.1, *) { return toolbarVerticalEdge }
        #endif
        return nil
    }
}

/// The app owns playback. Only the presentation changes with the usable window size.
@MainActor struct RootView: View {
    @Environment(StationsStore.self) private var stations
    @Environment(\.playerActionEdge) private var actionEdge
    @Environment(\.layoutDirection) private var direction
    @State private var bootstrapped = false
    @State private var showsTwoPanes: Bool?
    // The catalog has one detail destination. Repeated requests from the
    // adjacent player must still leave the list one Back tap away.
    @State private var path: [PlayerStation] = []
    @State private var safariURL: URL?

    var body: some View {
        ZStack {
            // Only the measurement ignores the keyboard. Focusing search must not
            // replace its navigation stack, but the list still needs keyboard insets.
            Color.clear
                .onGeometryChange(for: Bool.self) { geometry in
                    geometry.size.width >= 641 && geometry.size.height >= 600
                } action: { showsTwoPanes = $0 }
                .ignoresSafeArea(.keyboard)
                .allowsHitTesting(false)

            if !bootstrapped || showsTwoPanes == nil {
                LoadingScreen(error: loadingError) { await stations.load() }
            } else if showsTwoPanes == true {
                HStack(spacing: 0) {
                    catalog(wide: true, popup: .constant(false))
                        .frame(minWidth: 320, maxWidth: 400)
                        .environment(\.layoutDirection, direction)
                    Divider()
                    WidePlayer(path: $path, safariURL: $safariURL)
                        .frame(minWidth: 320)
                        .environment(\.layoutDirection, direction)
                }
                // Reverse only the pane order. Both children keep their original
                // reading direction and presentation state when the edge changes.
                .environment(\.layoutDirection, paneOrder)
            } else {
                // Mount the popup only on compact windows. A persistent popup host can
                // retain the empty content created while the second pane was visible.
                CompactPlayer(path: $path, safariURL: $safariURL) { popup in
                    catalog(wide: false, popup: popup)
                }
            }
        }
        .tint(Color(uiColor: Config.tintColor))
        .sheet(isPresented: safariPresented) {
            if let url = safariURL {
                SafariView(url: url)
            }
        }
        .task {
            if stations.loadState == .idle { await stations.load() }
        }
        .onChange(of: stations.loadState, initial: true) { _, state in
            if state == .loaded { bootstrapped = true }
        }
    }

    private var paneOrder: LayoutDirection {
        guard actionEdge == .leading else { return direction }
        return direction == .rightToLeft ? .leftToRight : .rightToLeft
    }

    private func catalog(wide: Bool, popup: Binding<Bool>) -> some View {
        NavigationStack(path: $path) {
            StationsScreen(isPopupOpen: popup, showsPlayerBesideList: wide)
                .navigationDestination(for: PlayerStation.self) { selection in
                    StationInfoScreen(station: selection.station)
                }
        }
    }

    private var loadingError: String? {
        if case .failed(let message) = stations.loadState { return message }
        return nil
    }

    private var safariPresented: Binding<Bool> {
        Binding(
            get: { safariURL != nil },
            set: { if !$0 { safariURL = nil } }
        )
    }
}

@MainActor private struct WidePlayer: View {
    @Environment(StationsStore.self) private var stations
    @Binding var path: [PlayerStation]
    @Binding var safariURL: URL?
    @State private var optionsSession = PlayerOptionsSession()

    var body: some View {
        Group {
            if stations.currentStation != nil {
                NowPlayingView(
                    optionsSession: optionsSession,
                    requestInfo: { path = [PlayerStation($0)] },
                    requestWebsite: { _, url in safariURL = url }
                )
            } else {
                ContentUnavailableView("player.chooseStation", systemImage: "radio")
                    .background(GradientBackground())
            }
        }
        .onChange(of: stations.currentStation.map(PlayerStation.init)) { optionsSession.invalidate() }
        .onDisappear { optionsSession.invalidate() }
    }
}

@MainActor private struct CompactPlayer<Catalog: View>: View {
    @Environment(StationsStore.self) private var stations
    @Binding var path: [PlayerStation]
    @Binding var safariURL: URL?
    let catalog: (Binding<Bool>) -> Catalog
    @State private var optionsSession = PlayerOptionsSession()
    @State private var barPresented = false
    @State private var popupOpen = false
    /// Requests queued by the options sheet; run from `popupDidClose` so the push/presentation
    /// only starts after the popup has fully closed.
    @State private var pendingInfo: SwiftRadioCore.RadioStation?
    @State private var pendingSafari: (stationID: String, url: URL)?

    var body: some View {
        Group {
            catalog($popupOpen)
                .popup(isBarPresented: $barPresented, isPopupOpen: $popupOpen, onClose: popupDidClose) {
                    NowPlayingView(
                        optionsSession: optionsSession,
                        requestInfo: { station in
                            pendingInfo = station
                            popupOpen = false
                        },
                        requestWebsite: { station, url in
                            pendingSafari = (station.id, url)
                            popupOpen = false
                        }
                    )
                }
                .popupBarStyle(Self.popupBarStyle)
                .popupInteractionStyle(.drag)
                .popupBarProgressViewStyle(.bottom)
                .popupCloseButtonStyle(.chevron)
                // Names the bar for UI tests and accessibility tooling. The library keeps
                // supplying the bar's own VoiceOver label from the popup item's title,
                // which a custom popup title view would drop.
                .popupBarCustomizer { bar in
                    bar.accessibilityIdentifier = "popupBar"
                    bar.tintColor = Config.tintColor
                }
        }
        .onDisappear {
            optionsSession.invalidate()
            pendingInfo = nil
            pendingSafari = nil
        }
        .onChange(of: stations.currentStation.map(PlayerStation.init), initial: true) { previous, station in
            if previous != station {
                optionsSession.invalidate()
                pendingInfo = nil
                pendingSafari = nil
            }
            if station != nil {
                barPresented = true
            } else if popupOpen {
                // Finish closing content before removing its bar. Future pushes/presentations
                // should also run from onClose, after any options sheet has dismissed.
                popupOpen = false
            } else {
                barPresented = false
            }
        }
    }

    /// Matches the UIKit reference's `.prominent` bar. `.default` is not equivalent: it resolves to
    /// floating on iOS 17/18 and to floating compact on iOS 26, where prominent maps to floating.
    private static var popupBarStyle: LNPopupBar.Style {
        if #available(iOS 26, *) {
            return .floating
        } else {
            return .prominent
        }
    }

    private func popupDidClose() {
        optionsSession.invalidate()
        if let station = pendingInfo {
            pendingInfo = nil
            if let current = stations.currentStation, PlayerStation(station) == PlayerStation(current) {
                path = [PlayerStation(current)]
            }
        }
        if let request = pendingSafari {
            pendingSafari = nil
            if let current = stations.currentStation, request.stationID == current.id,
               current.website.flatMap({ URL(string: $0) }) == request.url {
                safariURL = request.url
            }
        }
        if stations.currentStation == nil { barPresented = false }
    }
}
