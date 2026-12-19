import AppIntents
import Core

/// Activity as shown to Siri, Shortcuts and the widget.
enum ActivityOption: String, AppEnum {
    case football
    case basketball
    case free

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Activity"
    static let caseDisplayRepresentations: [ActivityOption: DisplayRepresentation] = [
        .football: "Football",
        .basketball: "Basketball",
        .free: "Free session",
    ]

    var kind: ActivityKind { ActivityKind(rawValue: rawValue) ?? .free }
}
