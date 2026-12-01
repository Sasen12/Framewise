import SwiftUI

struct ColorAdjustmentSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let valueLabel: String
    let onEditingChanged: (Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Slider(value: $value, in: range, onEditingChanged: onEditingChanged) {
                Text(title)
            }
            .labelsHidden()
            .font(.system(size: 11, weight: .medium))
            .accessibilityValue(Text(valueLabel))
            .accessibilityHint("Adjusts the selected video clip.")

            Text(valueLabel)
                .font(.system(size: 10, weight: .regular, design: .monospaced))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(minWidth: 54, alignment: .trailing)
        }
    }
}
