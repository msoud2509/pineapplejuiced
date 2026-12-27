import AppKit

extension NSImage {
    static let pineapple: NSImage = {
        guard let url = Bundle.main.url(forResource: "pineapple", withExtension: "svg")
                    ?? Bundle.module.url(forResource: "pineapple", withExtension: "svg"),
              let image = NSImage(contentsOf: url) 
        else {
            fatalError("pineapple.svg is missing from the app's resources")
        }
        image.isTemplate = true
        return image
    }()
}
