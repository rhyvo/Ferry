import Foundation

func runFerryUIKitTests() {
    let code = unindented(repoText("Sources/FerryUI.swift"))
    check(code.contains("""
        if done {
        Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
        .accessibilityLabel(String(localized: "Done"))
        } else if let mark {
        mark.font(.title2)
        } else {
        ZStack {
        Circle().stroke(Color.secondary.opacity(0.5), lineWidth: 1.5)
        Text(verbatim: "\\(number)").font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
        }
        .accessibilityLabel(String(localized: "Step \\(number)"))
        }
        }
        .frame(width: 24, height: 24)
        VStack(
        """), "a checklist step: tick when done, else its mark, else its number; each with its own VoiceOver label")
    check(code.components(separatedBy: ".accessibilityLabel(String(localized: \"Step \\(number)\"))").count - 1 == 1
          && !code.contains(".accessibilityLabel(done ?"), "\"Step N\" labels only the number")
    check(code.contains("""
        Text(title).font(.callout.weight(.semibold))
        if let text {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        detail
        }
        Spacer()
        actions
        """), "a banner's detail sits under its title and text, before its buttons")
}
