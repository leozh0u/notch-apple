//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import Defaults
import SwiftUI

struct TabModel: Identifiable {
    let id = UUID()
    let label: String
    let icon: String
    let view: NotchViews
}

let tabs = [
    TabModel(label: "Home", icon: "house.fill", view: .home),
    TabModel(label: "Shelf", icon: "tray.fill", view: .shelf),
    TabModel(label: "Agents", icon: "sparkles", view: .agents),
    TabModel(label: "Recents", icon: "clock.arrow.circlepath", view: .recents)
]

struct TabSelectionView: View {
    @EnvironmentObject private var vm: BoringViewModel
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var agents = AgentMonitor.shared
    @Default(.boringShelf) private var shelf
    @Default(.agentPanel) private var agentPanel
    @Default(.recentsPanel) private var recentsPanel
    @Namespace var animation
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs.filter { vm.isAvailable($0.view) }) { tab in
                    TabButton(label: tab.label, icon: tab.icon, selected: vm.displayedView == tab.view) {
                        withAnimation(.smooth) {
                            vm.isSpotifySearchFocused = false
                            vm.isSpotifyBrowserPresented = false
                            coordinator.currentView = tab.view
                            vm.endShelfPreview()
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if tab.view == .agents && !agents.list.waiting.isEmpty {
                            Circle().fill(Color.notchViolet).frame(width: 6, height: 6).offset(x: -8, y: -2)
                        }
                    }
                    .help(tab.label)
                    .accessibilityLabel(tab.label)
                    .accessibilityAddTraits(tab.view == vm.displayedView ? .isSelected : [])
                    .frame(height: 26)
                    .foregroundStyle(tab.view == vm.displayedView ? .white : .gray)
                    .background {
                        if tab.view == vm.displayedView {
                            Capsule()
                                .fill(Color(nsColor: .secondarySystemFill))
                                .matchedGeometryEffect(id: "capsule", in: animation)
                        } else {
                            Capsule()
                                .fill(Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                                .hidden()
                        }
                    }
            }
        }
        .clipShape(Capsule())
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}
