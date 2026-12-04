import SwiftUI
import RepWiseCore

/// A man and a woman, front or back, with the muscles this program works coloured in.
struct BodyPicture: View {
    let programId: String
    let back: Bool

    var body: some View {
        let main = BodyMap.mainText(BodyMap.levels(programId))
        Image(BodyPictures.of(programId).side(back: back))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityLabel((back ? tr("Back of the body") : tr("Front of the body")) + ": "
                                + (main.map { tr("works {0}", $0) } ?? tr("works the whole body")))
    }
}
