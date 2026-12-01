import SwiftUI

struct InspectorSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let valueLabel: String
    let accessibilityHint: String
    let onEditingChanged: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                Spacer(minLength: 4)
                Text(valueLabel)
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Slider(value: $value, in: range, onEditingChanged: onEditingChanged)
            .font(.system(size: 11, weight: .medium))
            .accessibilityValue(Text(valueLabel))
            .accessibilityLabel(Text(title))
            .accessibilityHint(accessibilityHint)
        }
    }
}
