import SwiftUI

/// きつねに3勝して初段になったときの卒業のお知らせ。あとから稽古の画面でも読み返せる。
struct GraduationView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HatoTeacher(mood: .happy).frame(width: 120).padding(.top, 28)
                VStack(spacing: 6) {
                    Text("卒業おめでとう!").font(Theme.title(32, relativeTo: .largeTitle)).foregroundStyle(Theme.ink)
                    Text("はと先生の将棋教室 初段").font(.headline).foregroundStyle(Theme.accent)
                }
                Text("🦊きつねや、それより強い相手に、自分の力で3回勝ちました。もう初心者ではありません。基本を教える私の役目は、ここまでです。\n\nこれからもっと強くなるには、もっと広い世界で指すのがいちばんです。")
                    .font(.body).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 16) {
                    Text("次の一歩").font(Theme.title(21)).foregroundStyle(Theme.ink)
                    step("cpu", "もっと強い将棋アプリへ", "強さを細かく選べるアプリで、少し強い相手に挑み続けましょう。")
                    step("person.2.fill", "オンラインで人と対局", "同じくらいの強さの人と指すと、読みも度胸もつきます。")
                    step("house.fill", "近くの道場や将棋教室へ", "本物の盤と駒で指し、終わったら相手と感想戦をしてみましょう。")
                }
                .frame(maxWidth: .infinity, alignment: .leading).card()
                Text("もちろん、この教室はいつでも開いています。🦅たか(二段)と🐲りゅう(免許皆伝)も、挑戦を待っていますよ。")
                    .font(.callout).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
                Button("ありがとう、はと先生") { dismiss() }.buttonStyle(PrimaryButton())
            }
            .padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
        }
        .background(Theme.ground)
    }

    private func step(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(Theme.good).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                Text(text).font(.footnote).foregroundStyle(Theme.sub).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
