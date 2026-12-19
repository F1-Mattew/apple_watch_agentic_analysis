import SwiftUI
import Core

/// One row per permission with a status icon.
struct PermissionsList: View {
    @ObservedObject var model: PermissionsModel

    var body: some View {
        ForEach(Permission.allCases, id: \.self) { permission in
            HStack {
                VStack(alignment: .leading) {
                    Text(permission.title)
                    Text(permission.reason)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                StatusIcon(status: model.status(of: permission))
            }
        }
    }
}

struct StatusIcon: View {
    let status: PermissionStatus

    var body: some View {
        switch status {
        case .granted:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .denied:
            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .notDetermined:
            Image(systemName: "circle").foregroundStyle(.secondary)
        }
    }
}

/// Device capabilities as label/value rows.
struct CapabilitiesList: View {
    let capabilities: DeviceCapabilities

    var body: some View {
        LabeledContent("Model", value: capabilities.model)
        LabeledContent("OS", value: capabilities.osVersion)
        LabeledContent("Accelerometer", value: "\(capabilities.accelMaxHz) Hz")
        LabeledContent("Device motion", value: "\(capabilities.deviceMotionMaxHz) Hz")
        LabeledContent("Barometer", value: capabilities.hasBarometer ? "Yes" : "No")
    }
}
