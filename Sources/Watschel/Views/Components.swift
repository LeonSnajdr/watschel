import SwiftUI

/// Rounded list of settings.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider() }
                    row.frame(minHeight: 44)
                }
            }
        }
        .padding(.horizontal, 14)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 18))
    }
}

/// Label on the left, control on the right.
struct Row<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            control
        }
    }
}

struct ToggleRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        Row(title: title, detail: detail) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(.duckGreen)
        }
    }
}

struct ChickStepper: View {
    @Binding var count: Int

    var body: some View {
        HStack(spacing: 4) {
            button("minus", "Weniger Küken", -1)
            Text("\(count)").fontWeight(.semibold).monospacedDigit().frame(width: 20)
            button("plus", "Mehr Küken", 1)
        }
    }

    private func button(_ symbol: String, _ label: String, _ change: Int) -> some View {
        Button(label, systemImage: symbol) { count += change }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .disabled(!(0...AppModel.maxChicks).contains(count + change))
    }
}

/// Picture with a title below, for choosing something.
struct PictureTile<Picture: View>: View {
    let title: String
    let isSelected: Bool
    var width: CGFloat = 86
    var height: CGFloat = 86
    @ViewBuilder var picture: Picture

    var body: some View {
        VStack(spacing: 4) {
            picture
                .frame(width: width, height: height)
                .background(.quaternary.opacity(0.6))
                .clipShape(.rect(cornerRadius: 18))
                .overlay {
                    RoundedRectangle(cornerRadius: 18).strokeBorder(Color.duckGreen, lineWidth: isSelected ? 3 : 0)
                }
                .highlightsHover(in: AnyShape(.rect(cornerRadius: 18)))
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
        }
        .contentShape(.rect)
    }
}

/// The one big button of a window.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(Color.duckGreen.opacity(configuration.isPressed ? 0.8 : 1), in: .capsule)
            .contentShape(.capsule)
    }
}
