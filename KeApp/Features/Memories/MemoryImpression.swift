import SwiftUI

struct MemoryImpression: Decodable {
    struct Part: Decodable {
        let title: String
        let body: String
    }

    let ok: Bool
    let reason: String?
    let updated_at: String?
    let model: String?
    let sections: [Part]?

    var footer: String {
        let time = updated_at.map { String($0.dropFirst(5).prefix(11)) }
        let author = model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [time, author.isEmpty ? "模型未记录" : "\(author) 写的"]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

struct MemoryImpressionView: View {
    let api: APIClient
    @Environment(\.dismiss) private var dismiss
    @State private var report: MemoryImpression?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            Group {
                if let report, report.ok, let sections = report.sections, !sections.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: ImpressionStyle.margin) {
                            ForEach(sections.indices, id: \.self) { index in
                                VStack(alignment: .leading, spacing: ImpressionStyle.gap) {
                                    Text(sections[index].title).font(ImpressionStyle.heading)
                                        .accessibilityAddTraits(.isHeader)
                                    Text(sections[index].body).font(KeFont.body())
                                        .lineSpacing(ImpressionStyle.leading)
                                }
                            }
                            Text(report.footer).font(ImpressionStyle.footer)
                                .foregroundStyle(KeColor.inkSoft)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(ImpressionStyle.margin)
                    }
                } else if failed || report != nil {
                    VStack(spacing: ImpressionStyle.gap) {
                        Text(report?.reason ?? (failed ? "暂时读不到印象" : "今天的印象还没写好"))
                        Button("再试一次") { attempt += 1 }
                    }
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(KeColor.ink)
            .background(KeColor.paper)
            .navigationTitle("柯眼里的你")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("合上") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.light)
        .tint(KeColor.accentText)
        .task(id: attempt) {
            failed = false
            report = nil
            do { report = try await api.memoryImpression() }
            catch { failed = !Task.isCancelled }
        }
    }
}
