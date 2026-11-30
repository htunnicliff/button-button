import CoreTransferable
import UniformTypeIdentifiers

/// A keycode being dragged from the palette or a key onto another key.
/// Travels as text ("0x0004") so it can also be dropped into any text field.
struct KeycodeDrag: Transferable {
    let code: UInt16

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(
            exporting: { Keycodes.hex($0.code) },
            importing: { text in
                guard let code = Keycodes.parseKeycode(text) else { throw CocoaError(.coderInvalidValue) }
                return KeycodeDrag(code: code)
            })
    }
}
