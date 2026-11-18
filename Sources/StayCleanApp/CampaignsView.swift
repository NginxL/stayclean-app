import StayCleanCore
import SwiftUI

/// The attack campaigns the scanner knows, newest first.
struct CampaignsView: View {
    let campaigns: [Campaign]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(campaigns.sorted { $0.firstSeen > $1.firstSeen }, id: \.id) { campaign in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(campaign.name).font(.headline)
                            Spacer()
                            Text(campaign.firstSeen)
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text(campaign.summary)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Divider()
                Text("Add your own in ~/\(IndicatorSet.userDirectory) as JSON files. They are loaded at the next launch.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
        .frame(width: 420, height: 440)
    }
}
