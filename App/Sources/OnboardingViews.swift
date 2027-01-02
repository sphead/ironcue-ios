import SwiftUI
import AuthenticationServices
import RepWiseCore

// MARK: - Step 1: Sign in

/// One screen: the message and sign-in together (no slides to swipe through).
struct SignInView: View {
    var body: some View { SignInPanel() }
}

/// The message and sign-in together. After signing out: "Welcome back" with the saved account.
struct SignInPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @State private var doc: LegalDoc?
    @State private var error: String?
    @State private var saved = SavedLogin.load()
    @State private var other = false

    var body: some View {
        ZStack(alignment: .top) {
            TabPageBackground()
            IronShow(act: .cycle, iron: 320).frame(maxWidth: .infinity).frame(height: 320).padding(.top, 44)
            LinearGradient(stops: [.init(color: Brand.page.opacity(0), location: 0.28), .init(color: Brand.page, location: 0.52)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            HStack { Spacer(); LanguageButton() }.padding(.horizontal, 18).padding(.top, 6).zIndex(1)
            VStack(alignment: .leading, spacing: 10) {
                Spacer(minLength: 220)
                if let s = saved, !other { back(s) } else { first }
                legal
            }
            .padding(.horizontal, 24).padding(.bottom, 8)
        }
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
    }

    @ViewBuilder private var first: some View {
        LogoMark(size: 56).clipShape(RoundedRectangle(cornerRadius: 16)).accessibilityHidden(true)
        Text(tr("Your iron starts rough")).font(Typo.page(44)).foregroundStyle(Brand.ink)
            .fixedSize(horizontal: false, vertical: true)
        Text(tr("Your coach suggests each weight, and you decide what to lift. New phone? Use the same sign-in as before and your workouts come back.")).font(Typo.body).foregroundStyle(Brand.muted)
            .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
        problem
        apple
        google(tr("Continue with Google"))
        if saved != nil { QuietWord(tr("Back")) { other = false }.frame(maxWidth: .infinity) }
        else { SecondaryButton(title: tr("Continue without an account")) { model.skipSignIn() } }
    }

    @ViewBuilder private func back(_ s: SavedLogin) -> some View {
        let name = s.name.trimmingCharacters(in: .whitespaces)
        Text(tr("Welcome back")).font(Typo.page(44)).foregroundStyle(Brand.ink)
        VStack(spacing: 0) {
            Divider().overlay(Brand.line)
            HStack(spacing: 14) {
                if let p = SavedLogin.picture() { Image(uiImage: p).resizable().scaledToFill().frame(width: 52, height: 52).clipShape(Circle()).accessibilityHidden(true) }
                else { Avatar(name: name.isEmpty ? tr("Your account") : name, size: 52) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(name.isEmpty ? tr("Your account") : name).font(Typo.headline).foregroundStyle(Brand.ink)
                    Small(s.provider == "apple" ? tr("Signed in with Apple last time") : tr("Signed in with Google last time"))
                }
                Spacer()
                Menu {
                    Button(tr("Remove from this phone"), role: .destructive) { SavedLogin.forget(); saved = nil }
                } label: { Image(systemName: "ellipsis").foregroundStyle(Brand.muted).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel(tr("More"))
            }
            .padding(.vertical, 12)
            Divider().overlay(Brand.line)
        }
        problem
        if s.provider == "apple" { apple } else { google(name.isEmpty ? tr("Continue") : tr("Continue as {0}", String(name.split(separator: " ").first ?? ""))) }
        BigButton(tr("Use another account"), enabled: !model.signingIn, quiet: true) { other = true }
        QuietWord(tr("Continue without an account")) { model.skipSignIn() }.frame(maxWidth: .infinity)
    }

    @ViewBuilder private var problem: some View {
        if let e = error ?? model.signInError {
            Text(e).font(Typo.small).foregroundStyle(Brand.down).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var apple: some View {
        SignInWithAppleButton(.continue) { request in
            request.requestedScopes = [.fullName, .email]
        } onCompletion: { result in
            switch result {
            case .success(let auth):
                guard let cred = auth.credential as? ASAuthorizationAppleIDCredential else { return }
                let name = [cred.fullName?.givenName, cred.fullName?.familyName]
                    .compactMap { $0 }.joined(separator: " ")
                let token = cred.identityToken.flatMap { String(data: $0, encoding: .utf8) }
                model.signedInWithApple(Account(userId: cred.user, name: name.isEmpty ? nil : name, email: cred.email), identityToken: token)
            case .failure(let e):
                let code = (e as NSError).code
                if (e as? ASAuthorizationError)?.code != .canceled {
                    error = tr("Sign in with Apple didn't work. You can continue without an account and sign in later.")
                        + " (" + tr("error {0}", String(code)) + ")"
                }
            }
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        .frame(height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .disabled(model.signingIn)
    }

    /// The same size and weight as Apple's button, as Apple asks.
    private func google(_ title: String) -> some View {
        Button { error = nil; model.signInWithGoogle() } label: {
            HStack(spacing: 8) {
                Text("G").font(.system(size: 20, weight: .bold)).foregroundStyle(Color(red: 0.259, green: 0.522, blue: 0.957)).accessibilityHidden(true)
                Text(model.signingIn ? tr("Signing in…") : title).font(.system(size: 21, weight: .medium)).foregroundStyle(.black).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Brand.line))
        }
        .buttonStyle(.plain).disabled(model.signingIn)
    }

    private var legal: some View {
        HStack(spacing: 4) {
            Text(tr("By continuing you agree to the")).foregroundStyle(Brand.muted)
            Button(tr("Terms")) { doc = .terms }
            Text(tr("and")).foregroundStyle(Brand.muted)
            Button(tr("Privacy Policy")) { doc = .privacy }
        }
        .font(Typo.small)
        .tint(Brand.link)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 44)
    }
}

// MARK: - Your backup on a new phone

/// Plates slide onto a bar: one when it starts, one when the backup is found, the rest with the real count of workouts.
/// Nothing is shown in the first moment, so a quick restore doesn't flash.
struct RestoreView: View {
    let coming: (done: Int, of: Int)?
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var show = false
    private var on: Int { coming.map { 2 + Int(4 * Double($0.done) / Double(max($0.of, 1))) } ?? 1 }

    private func plate(_ i: Int) -> some View {
        RoundedRectangle(cornerRadius: 4).fill(Brand.blue).frame(width: 13, height: [76, 76, 60][(i / 2) % 3])
            .opacity(i < on ? 1 : 0).offset(x: i < on || still ? 0 : (i % 2 == 0 ? -24 : 24)).padding(.horizontal, 2)
            .animation(still ? nil : .spring(response: 0.42, dampingFraction: 0.7), value: on)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LogoMark(size: 56).clipShape(RoundedRectangle(cornerRadius: 16)).accessibilityHidden(true)
            Text(tr("Getting your workouts back")).font(Typo.page(44)).foregroundStyle(Brand.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 14).padding(.bottom, 26)
            HStack(spacing: 0) {
                Rectangle().fill(Brand.muted).frame(width: 18, height: 6)
                plate(4); plate(2); plate(0)
                Rectangle().fill(Brand.muted).frame(height: 6)
                plate(1); plate(3); plate(5)
                Rectangle().fill(Brand.muted).frame(width: 18, height: 6)
            }
            .frame(height: 76).accessibilityHidden(true)
            Text(coming.flatMap { $0.of > 0 ? tr("{0} of {1} workouts", String($0.done), String($0.of)) : nil } ?? tr("Looking for your backup…"))
                .font(Typo.headline).foregroundStyle(Brand.ink).padding(.top, 22)
            Small(tr("Each plate loads as your workouts arrive.")).padding(.top, 2)
        }
        .padding(.horizontal, 24)
        .opacity(show ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Brand.page)
        .task { try? await Task.sleep(for: .milliseconds(700)); show = true }
    }
}

/// No connection while looking for a backup on a new phone.
struct RestoreOfflineView: View {
    let again: () -> Void
    let without: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("No connection")).font(Typo.page(44)).foregroundStyle(Brand.ink)
            Text(tr("We couldn't look for your workouts. Nothing is lost: if you have a backup, it's still on your account.")).font(Typo.body).foregroundStyle(Brand.muted)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
            BigButton(tr("Try again")) { again() }
            QuietWord(tr("Set up now, restore later")) { without() }.frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Brand.page)
    }
}

// MARK: - Step 2: Health & safety + consent

/// The health and safety notice, the Terms and the Privacy Policy in one small box that scrolls on its own.
struct LegalScrollBox: View {
    var showSafety = true
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if showSafety {
                    Text(tr("Health and safety")).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                    ForEach(Array(LegalText.healthSafetySummary.enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(Typo.label).foregroundStyle(Brand.ink)
                            Text(item.body).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                    }
                }
                Text(tr("Terms of Use")).font(Typo.bodyBold).foregroundStyle(Brand.ink).padding(.top, 6)
                Text(LegalText.terms).font(Typo.small).foregroundStyle(Brand.ink)
                Text(tr("Privacy Policy")).font(Typo.bodyBold).foregroundStyle(Brand.ink).padding(.top, 6)
                Text(LegalText.privacy).font(Typo.small).foregroundStyle(Brand.ink)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Brand.line))
    }
}

/// First launch: three things to know, one tick (with the full texts one tap away) and one button.
struct ConsentView: View {
    @Environment(AppModel.self) private var model
    @State private var agree = false
    @State private var tried = false
    @State private var hits = 0
    @State private var doc: LegalDoc?
    @State private var safety = false

    var body: some View { looks.boxed() }
    @ViewBuilder private var looks: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                IronShow(act: .rock, iron: 172, strikes: hits).frame(maxWidth: .infinity).frame(height: 150)
                Text(tr("Before you start")).font(Typo.page(42)).foregroundStyle(Brand.ink)
                Text(tr("Three things, then you're in.")).font(Typo.body).foregroundStyle(Brand.muted)
                VStack(spacing: 0) {
                    Button { safety = true } label: {
                        row("heart", tr("Not medical advice"), tr("Suggestions are estimates. You decide what to lift. Lifting has real risks: stop if something feels wrong."))
                    }
                    .buttonStyle(.plain)
                    Rectangle().fill(Brand.divider).frame(height: 1)
                    row("lock", tr("Your workouts are private"), tr("No ads. We only back them up if you sign in and say yes."))
                    Rectangle().fill(Brand.divider).frame(height: 1)
                    row("person", tr("For people {0} and over", LegalText.minAge), nil)
                }
                .modifier(GroupLook(pad: 4))

                VStack(alignment: .leading, spacing: 4) {
                    CheckRow(text: tr("I've read the health and safety notice, I agree to the Terms of Use and Privacy Policy, and I am {0} or older.", LegalText.minAge), checked: $agree)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) { links }
                        VStack(alignment: .leading, spacing: 0) { links }
                    }
                }
                .padding(16)
                .background(agree ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(agree ? Brand.blueBorder : Brand.line))

                if tried && !agree { Text(tr("Please tick the box to continue.")).font(Typo.small).foregroundStyle(Brand.down) }
                PrimaryButton(title: tr("Agree and continue")) {
                    tried = true
                    if agree { model.acceptTerms() }
                }
                SecondaryButton(title: tr("Back to sign-in")) { model.signOut() }
                Text(tr("Saved with your account if you sign in, so you're asked again only when the terms change."))
                    .font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
            .padding(18)
        }
        .onChange(of: agree) { _, on in if on { hits += 1 } }
        .sensoryFeedback(.impact(weight: .heavy), trigger: hits)
        .background(TabPageBackground())
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
        .sheet(isPresented: $safety) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(LegalText.healthSafetySummary.enumerated()), id: \.offset) { _, item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                                Text(item.body).font(Typo.body).foregroundStyle(Brand.muted)
                            }
                        }
                    }
                    .padding(20)
                }
                .background(Brand.page)
                .navigationTitle(tr("Health and safety")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Close")) { safety = false } } }
            }
        }
    }

    @ViewBuilder private var links: some View {
        Group {
            Button(tr("Health and safety")) { safety = true }
            Button(tr("Terms of Use")) { doc = .terms }
            Button(tr("Privacy Policy")) { doc = .privacy }
        }
        .font(Typo.label).tint(Brand.link).frame(minHeight: 44)
    }

    private func row(_ icon: String, _ title: String, _ sub: String?) -> some View {
        HStack(spacing: 14) {
            IconTile(icon: icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                if let sub { Text(sub).font(Typo.small).foregroundStyle(Brand.muted).multilineTextAlignment(.leading) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The terms changed after you accepted an earlier version: accept here, on the main screen.
struct TermsUpdateSheet: View {
    @Environment(AppModel.self) private var model
    let manageData: () -> Void
    @State private var agree = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("We updated our terms")).font(Typo.title).foregroundStyle(Brand.ink)
            Text(tr("Please read the new Terms of Use and Privacy Policy. Your workouts and settings stay as they are."))
                .font(Typo.small).foregroundStyle(Brand.muted)
            LegalScrollBox(showSafety: false).frame(maxHeight: 320)
            CheckRow(text: tr("I agree to the updated Terms of Use and Privacy Policy."), checked: $agree)
            PrimaryButton(title: tr("Accept"), enabled: agree) { if agree { model.acceptTerms() } }
            Button(tr("Export or delete my data"), action: manageData)
                .font(Typo.label).frame(maxWidth: .infinity, minHeight: 44).tint(Brand.muted)
        }
        .padding(20)
        .presentationDetents([.large])
        .interactiveDismissDisabled()
    }
}

// MARK: - Step 3: Health check

/// Step 2 of onboarding (one question), and (with onSaved) the "Update health check" screen opened from Account.
struct HealthCheckView: View {
    @Environment(AppModel.self) private var model
    /// Set when opened from Account: save in place and close instead of moving through onboarding.
    var onSaved: (() -> Void)? = nil
    @State private var applies: Bool?
    @State private var understood = false
    @State private var message: String?
    @State private var prefilled = false

    private var updating: Bool { onSaved != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !updating { StepHeader(step: 2, title: tr("Health check")) }
                Text(tr("Does any of this apply to you?")).font(Typo.page(38)).foregroundStyle(Brand.ink)

                Card {
                    ForEach(LegalText.healthSigns, id: \.self) { sign in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("•").foregroundStyle(Brand.muted)
                            Text(sign).font(Typo.body).foregroundStyle(Brand.ink)
                        }
                    }
                }

                HStack(spacing: 10) {
                    answerButton(tr("No, none of these"), selected: applies == false) { applies = false; message = nil }
                    answerButton(tr("Yes, at least one"), selected: applies == true) { applies = true; message = nil }
                }

                if applies == true {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "heart").font(.system(size: 32, weight: .semibold)).foregroundStyle(Brand.link)
                            .frame(width: 84, height: 84).overlay(Circle().stroke(Color(hex: 0xFFB454), lineWidth: 5)).frame(maxWidth: .infinity).accessibilityHidden(true)
                        Text(tr("Please talk to a doctor first")).font(Typo.title).frame(maxWidth: .infinity)
                        Text(tr("Based on your answers, get medical clearance before starting a strength program or training hard. Show your doctor what you plan to do. Until then, keep effort light and stop if you feel unwell."))
                            .font(Typo.body)
                        CheckRow(text: tr("I understand and will talk to a doctor before training hard."), checked: $understood)
                    }
                    .foregroundStyle(Brand.warnInk)
                    .padding(16)
                    .background(Brand.warnBg, in: RoundedRectangle(cornerRadius: 18))
                }

                Text(tr("Your answer isn't saved or sent anywhere; Ironcue only remembers whether it recommended seeing a doctor."))
                    .font(Typo.small).foregroundStyle(Brand.muted)

                if let message { Text(message).font(Typo.small).foregroundStyle(Brand.down) }

                PrimaryButton(title: updating ? tr("Save") : tr("Continue")) {
                    guard let applies else { message = tr("Please choose Yes or No."); return }
                    if applies && !understood { message = tr("Please confirm you'll talk to a doctor."); return }
                    model.completeHealthCheck(clearanceAdvised: applies)
                    onSaved?()
                }
            }
            .padding(24)
        }
        .background(Brand.page)
        .onAppear {
            if updating && !prefilled { applies = model.legal.clearanceAdvised }
            prefilled = true
        }
    }

    private func answerButton(_ t: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t)
                .font(Typo.label)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(selected ? .white : Brand.ink)
                .background(selected ? Brand.blue : Brand.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Brand.blue : Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Step 4: Your details (also reused as "Training settings")

struct DetailsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        OnboardingDetailsView(initial: Profile(displayName: model.account?.name))
    }
}

/// Onboarding step 3, one question per page: name → goal → experience → days & equipment → about you (optional).
/// "Training settings" later uses the single-page ProfileForm.
struct OnboardingDetailsView: View {
    @Environment(AppModel.self) private var model
    @State private var p: Profile
    @State private var page = 0
    @State private var ageText = ""
    @State private var bodyweightText = ""
    @State private var error: String?
    @State private var hits = 0
    /// The last page: what twelve weeks of this makes. The answers are checked before it shows.
    @State private var ready: Profile?
    private let pages = 5

    init(initial: Profile, page: Int = 0) { _p = State(initialValue: initial); _page = State(initialValue: page) }

    private var act: IronAct {
        switch page { case 0: .rock; case 1, 2: .shape(IronPiece.of(goal: p.goal)); default: .bar(p.daysPerWeek) }
    }

    var body: some View {
        if let ready { ThisIsYours(piece: IronPiece.of(goal: ready.goal)) { model.saveProfile(ready) } } else { questions }
    }

    private var questions: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if page > 0 {
                    Button { page -= 1; error = nil } label: { Image(systemName: "chevron.left").font(.headline) }
                        .accessibilityLabel(tr("Back"))
                        .tint(Brand.ink)
                }
                StepHeader(step: 3, title: tr("Your details"))
            }
            .padding(.horizontal, 24).padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    IronShow(act: act, iron: 172, strikes: hits).frame(maxWidth: .infinity).frame(height: 150)
                    Text(tr("Question {0} of {1}", page + 1, pages)).font(Typo.small).foregroundStyle(Brand.muted)
                    content
                }
                .padding(24)
            }

            VStack(spacing: 6) {
                if let error { Text(error).font(Typo.small).foregroundStyle(Brand.down).frame(maxWidth: .infinity, alignment: .leading) }
                PrimaryButton(title: page == pages - 1 ? tr("Build my first plan") : tr("Continue")) { next() }
                if page == pages - 1 {
                    Button(tr("Skip this step")) { p.sex = nil; ageText = ""; bodyweightText = ""; finish() }
                        .font(Typo.label).tint(Brand.link).frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 16)
        }
        .background(Brand.page)
        .sensoryFeedback(.impact(weight: .heavy), trigger: hits)
        .onAppear { Units.lbs = p.useLbs }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case 0:
            title(tr("What should your coach call you?"))
            TextField(tr("Alex"), text: Binding(get: { p.displayName ?? "" }, set: { p.displayName = String($0.prefix(40)); error = nil }))
                .textContentType(.givenName)
                .font(Typo.headline)
                .modifier(GroupLook(pad: 16))
        case 1:
            title(tr("What's your main goal?"))
            ForEach(Goal.allCases, id: \.self) { g in option(p.goal == g, g.label, g.blurb) { if p.goal != g { p.goal = g; hits += 1 } } }
        case 2:
            title(tr("How long have you been lifting?"))
            ForEach(Experience.allCases, id: \.self) { e in option(p.experience == e, e.label, e.blurb) { p.experience = e } }
        case 3:
            DaysAndGear(days: $p.daysPerWeek, gear: $p.equipment)
        default:
            title(tr("About you"))
            Text(tr("Optional. Lets the coach suggest your first weights instead of asking you to guess. Stays on this iPhone."))
                .font(Typo.small).foregroundStyle(Brand.muted)
            Text(tr("Sex")).font(Typo.headline)
            HStack(spacing: 8) {
                pill(tr("Male"), p.sex == "M") { p.sex = "M" }
                pill(tr("Female"), p.sex == "F") { p.sex = "F" }
                pill(tr("Skip"), p.sex == nil) { p.sex = nil }
            }
            field(tr("Age"), text: $ageText, keyboard: .numberPad)
            HStack(spacing: 10) {
                field(tr("Bodyweight ({0})", p.useLbs ? "lb" : "kg"), text: $bodyweightText, keyboard: .decimalPad)
                UnitSwitch(useLbs: p.useLbs) { flipUnits() }
            }
            Text(tr("kg or lb is used everywhere in the app. You can change it later.")).font(Typo.small).foregroundStyle(Brand.muted)
        }
    }

    /// Keeps the typed bodyweight meaning the same thing in the new unit (80 kg ↔ 176.4 lb).
    private func flipUnits() {
        let old = p.useLbs
        Units.lbs = old
        let kg = Double(bodyweightText.replacingOccurrences(of: ",", with: ".")).map { Units.fromDisplay($0) }
        p.useLbs = !old
        Units.lbs = p.useLbs
        if let kg { bodyweightText = Units.num(kg) }
    }

    private func next() {
        error = nil
        if page == 0 && (p.displayName ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
            error = tr("Please enter your name."); return
        }
        if page < pages - 1 { withAnimation { page += 1 } } else { finish() }
    }

    private func finish() {
        var out = p
        out.displayName = (p.displayName ?? "").trimmingCharacters(in: .whitespaces)
        if ageText.trimmingCharacters(in: .whitespaces).isEmpty {
            out.age = nil
        } else if let a = Int(ageText), (LegalText.minAge...99).contains(a) {
            out.age = a
        } else {
            error = tr("Ironcue is for adults 18 and over. Enter an age from 18 to 99, or leave it blank.")
            return
        }
        Units.lbs = out.useLbs
        out.bodyweightKg = Double(bodyweightText.replacingOccurrences(of: ",", with: "."))
            .flatMap { $0 > 0 ? Units.fromDisplay($0) : nil }
        withAnimation { ready = out }
    }

    private func title(_ t: String) -> some View {
        Text(t).font(Typo.page(40)).foregroundStyle(Brand.ink).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
    }

    private func option(_ selected: Bool, _ title: String, _ subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Typo.headline).foregroundStyle(selected ? Brand.blueInk : Brand.ink)
                Text(subtitle).font(Typo.small).foregroundStyle(Brand.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .padding(.horizontal, 18)
            .background(selected ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? Brand.blue : Brand.line, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func pill(_ t: String, _ selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(Typo.label)
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(selected ? .white : Brand.ink)
                .background(selected ? Brand.blue : Brand.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Brand.blue : Brand.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func field(_ label: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        TextField(label, text: text)
            .keyboardType(keyboard)
            .font(Typo.body)
            .modifier(GroupLook(pad: 14))
    }
}

/// "In 12 weeks, this is yours": the piece your goal makes, with one last hit, glowing red hot.
struct ThisIsYours: View {
    let piece: IronPiece
    let start: () -> Void
    @State private var busy = false
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                IronShow(act: .hot(piece), iron: 330).frame(maxWidth: .infinity).frame(height: 380).padding(.top, 20)
                Text(tr("In 12 weeks, this is yours")).font(Typo.page(42)).foregroundStyle(Brand.ink)
                Text(tr("Every workout shapes your iron. Finish your plan and it goes on your shelf.")).font(Typo.body).foregroundStyle(Brand.muted).padding(.bottom, 16)
                PrimaryButton(title: tr("Start shaping it")) { if !busy { busy = true; start() } }
            }
            .multilineTextAlignment(.center)
            .padding(24)
        }
        .background(TabPageBackground())
    }
}

// MARK: - Legal documents and safety

enum LegalDoc: String, Identifiable {
    case terms, privacy
    var id: String { rawValue }
    var title: String { self == .terms ? tr("Terms of Use") : tr("Privacy Policy") }
    var text: String { self == .terms ? LegalText.terms : LegalText.privacy }
}

struct LegalDocSheet: View {
    let doc: LegalDoc
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(doc.text).font(Typo.body).padding(20).textSelection(.enabled)
            }
            .navigationTitle(doc.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } } }
        }
    }
}

struct SafetySheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(LegalText.stopSigns).font(Typo.body)
                Text(tr("Use safety arms, pins or a spotter on heavy barbell lifts. Weights in Ironcue are suggestions; you decide what's safe. Ironcue is not medical advice."))
                    .font(Typo.body).foregroundStyle(Brand.muted)
                Spacer()
                PrimaryButton(title: tr("Got it")) { dismiss() }
            }
            .padding(24)
            .navigationTitle(tr("When to stop"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}


/// A small selectable card for training settings: title, optional line, blue when picked.
@ViewBuilder
func miniCard(_ title: String, _ sub: String?, _ selected: Bool, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        VStack(alignment: sub == nil ? .center : .leading, spacing: 2) {
            Text(title).font(Typo.bodyBold).foregroundStyle(Brand.ink).lineLimit(1)
            if let sub { Text(sub).font(Typo.caps).foregroundStyle(Brand.muted).lineLimit(2) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: sub == nil ? 48 : 64, alignment: sub == nil ? .center : .leading)
        .background(selected ? Brand.blueSoft : Brand.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(selected ? Brand.blue : Brand.line, lineWidth: selected ? 1.5 : 1))
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
}

/// The number of days is the picture; the equipment is three words in a row.
struct DaysAndGear: View {
    @Binding var days: Int
    @Binding var gear: Equipment
    private func name(_ e: Equipment) -> String { e == .fullGym ? tr("Full gym") : e == .dumbbells ? tr("Dumbbells") : tr("Body only") }
    private var split: String { days <= 3 ? tr("full body") : days == 4 ? tr("upper and lower") : tr("push, pull, legs") }
    var body: some View {
        Text(tr("I train")).font(Typo.page(44)).foregroundStyle(Brand.ink).accessibilityAddTraits(.isHeader)
        HStack(spacing: 0) {
            key("minus", tr("Fewer days"), days > 2) { days -= 1 }
            Text("\(days)").font(Typo.number(190)).foregroundStyle(Brand.ink).frame(width: 150).frame(height: 160)
            key("plus", tr("More days"), days < 6) { days += 1 }
        }
        .frame(maxWidth: .infinity)
        Text(tr("days a week") + ", " + split).font(Typo.jakarta(16)).foregroundStyle(Brand.muted).frame(maxWidth: .infinity)
        Text(tr("With")).font(Typo.headline).foregroundStyle(Brand.ink).padding(.top, 14)
        HStack(spacing: 8) {
            ForEach(Equipment.allCases, id: \.self) { e in
                let on = e == gear
                Button { gear = e } label: {
                    Text(name(e)).font(Typo.bodyBold).multilineTextAlignment(.center).foregroundStyle(on ? .white : Brand.ink).padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 60)
                        .background(on ? Brand.blue : Brand.chip, in: RoundedRectangle(cornerRadius: 12)).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        Text(gear.blurb).font(Typo.small).foregroundStyle(Brand.muted)
    }
    private func key(_ icon: String, _ say: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: icon).font(.system(size: 30, weight: .bold)).foregroundStyle(on ? Brand.link : Brand.edge).frame(width: 64, height: 64).contentShape(Circle()) }
            .buttonStyle(.plain).disabled(!on).accessibilityLabel(say)
    }
}
