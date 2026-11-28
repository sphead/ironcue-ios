import SwiftUI
import AuthenticationServices
import RepWiseCore

// MARK: - Step 1: Sign in

struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @State private var doc: LegalDoc?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                StepHeader(step: 1, title: tr("Sign in"))
                HStack(spacing: 12) {
                    LogoMark(size: 56)
                    Text(tr("Ironcue")).font(Typo.jakarta(32, .heavy)).foregroundStyle(Brand.ink)
                }
                Text(tr("A coach in your pocket that sets every weight, rep and rest for you, and adapts to how you actually lift."))
                    .font(Typo.jakarta(17, .regular, relativeTo: .title3))
                    .foregroundStyle(Brand.ink)

                VStack(alignment: .leading, spacing: 12) {
                    feature("target", tr("Tells you exactly what to lift today, and why"))
                    feature("clock", tr("Adjusts to tiredness, busy gyms and short on time"))
                    feature("chart.line.uptrend.xyaxis", tr("Tracks your progress and predicts your next milestone"))
                }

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
                .frame(height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                SecondaryButton(title: tr("Continue without an account")) { model.skipSignIn() }

                if let error {
                    Text(error).font(Typo.small).foregroundStyle(Brand.down)
                }

                Text(tr("Sign in to link your workouts to your Apple Account, ready for backup and sync. Without an account, everything stays on this iPhone."))
                    .font(Typo.small).foregroundStyle(Brand.muted)

                VStack(alignment: .leading, spacing: 4) {
                    Text(tr("By continuing you agree to the")).foregroundStyle(Brand.muted)
                    HStack(spacing: 16) {
                        Button(tr("Terms of Use")) { doc = .terms }
                        Button(tr("Privacy Policy")) { doc = .privacy }
                    }
                }
                .font(Typo.small)
                .tint(Brand.link)
            }
            .padding(24)
        }
        .background(Brand.page)
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
    }

    private func feature(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Brand.blue).frame(width: 28)
            Text(text).font(Typo.body).foregroundStyle(Brand.ink)
        }
    }
}

// MARK: - Step 2: Health & safety + consent

struct ConsentView: View {
    @Environment(AppModel.self) private var model
    @State private var readSafety = false
    @State private var agreeTerms = false
    @State private var adult = false
    @State private var tried = false
    @State private var doc: LegalDoc?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                StepHeader(step: 2, title: tr("Health and safety"))
                Text(tr("Before you start")).font(Typo.title).foregroundStyle(Brand.ink)
                Text(tr("Please read this health and safety notice. It matters.")).font(Typo.body).foregroundStyle(Brand.muted)

                Card {
                    ForEach(Array(LegalText.healthSafetySummary.enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title).font(Typo.bodyBold).foregroundStyle(Brand.ink)
                            Text(item.body).font(Typo.small).foregroundStyle(Brand.muted)
                        }
                        .padding(.vertical, 4)
                    }
                }

                HStack(spacing: 16) {
                    Button(tr("Read the Terms of Use")) { doc = .terms }
                    Button(tr("Privacy Policy")) { doc = .privacy }
                }
                .font(Typo.label)
                .tint(Brand.link)

                VStack(alignment: .leading, spacing: 14) {
                    CheckRow(text: tr("I've read the health and safety notice and understand that exercise carries risk."), checked: $readSafety)
                    CheckRow(text: tr("I agree to the Terms of Use and Privacy Policy."), checked: $agreeTerms)
                    CheckRow(text: tr("I am {0} or older.", LegalText.minAge), checked: $adult)
                }

                if tried && !(readSafety && agreeTerms && adult) {
                    Text(tr("Please tick all three boxes to continue.")).font(Typo.small).foregroundStyle(Brand.down)
                }

                PrimaryButton(title: tr("Agree and continue")) {
                    tried = true
                    if readSafety && agreeTerms && adult { model.acceptTerms() }
                }
                Button(tr("Back to sign-in")) { model.signOut() }
                    .font(Typo.label)
                    .frame(maxWidth: .infinity)
                    .tint(Brand.muted)
            }
            .padding(24)
        }
        .background(Brand.page)
        .sheet(item: $doc) { LegalDocSheet(doc: $0) }
    }
}

// MARK: - Step 3: Health check

/// Step 3 of onboarding, and (with onSaved) the "Retake health check" screen opened from Account.
struct HealthCheckView: View {
    @Environment(AppModel.self) private var model
    /// Set when opened from Account: save in place and close instead of moving through onboarding.
    var onSaved: (() -> Void)? = nil
    @State private var answers: [Bool?] = Array(repeating: nil, count: LegalText.healthQuestions.count)
    @State private var understood = false
    @State private var message: String?
    @State private var prefilled = false

    private var anyYes: Bool { answers.contains(true) }
    private var updating: Bool { onSaved != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !updating { StepHeader(step: 3, title: tr("Health check")) }
                Text(updating ? tr("Update your health check") : tr("Quick health check")).font(Typo.title).foregroundStyle(Brand.ink)
                if updating {
                    // Answers are never stored, but a last result of "no doctor needed" means every answer was No.
                    Text(model.legal.clearanceAdvised
                         ? tr("Last time, Ironcue recommended seeing a doctor. Answer again to update that.")
                         : tr("Your last answers were all No. Change only what's different now."))
                        .font(Typo.body).foregroundStyle(Brand.ink)
                }
                Text(tr("Answer honestly. Your answers aren't saved or sent anywhere; Ironcue only remembers whether it recommended seeing a doctor."))
                    .font(Typo.body).foregroundStyle(Brand.muted)

                ForEach(LegalText.healthQuestions.indices, id: \.self) { i in
                    Card {
                        Text(LegalText.healthQuestions[i]).font(Typo.body).foregroundStyle(Brand.ink)
                        HStack(spacing: 10) {
                            answerButton(tr("No"), selected: answers[i] == false) { answers[i] = false }
                            answerButton(tr("Yes"), selected: answers[i] == true) { answers[i] = true }
                        }
                    }
                }

                if anyYes {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tr("Please talk to a doctor first")).font(Typo.headline)
                        Text(tr("Based on your answers, get medical clearance before starting a strength program or training hard. Show your doctor what you plan to do. Until then, keep effort light and stop if you feel unwell."))
                            .font(Typo.body)
                        CheckRow(text: tr("I understand and will talk to a doctor before training hard."), checked: $understood)
                    }
                    .foregroundStyle(Brand.warnInk)
                    .padding(16)
                    .background(Brand.warnBg, in: RoundedRectangle(cornerRadius: 18))
                }

                if let message { Text(message).font(Typo.small).foregroundStyle(Brand.down) }

                PrimaryButton(title: updating ? tr("Save") : tr("Continue")) {
                    if answers.contains(where: { $0 == nil }) { message = tr("Please answer every question."); return }
                    if anyYes && !understood { message = tr("Please confirm you'll talk to a doctor."); return }
                    model.completeHealthCheck(clearanceAdvised: anyYes)
                    onSaved?()
                }
            }
            .padding(24)
        }
        .background(Brand.page)
        .onAppear {
            if updating && !prefilled && !model.legal.clearanceAdvised {
                answers = Array(repeating: false, count: LegalText.healthQuestions.count)
            }
            prefilled = true
        }
    }

    private func answerButton(_ t: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t)
                .font(Typo.label)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(selected ? .white : Brand.ink)
                .background(selected ? Brand.blue : Brand.page, in: RoundedRectangle(cornerRadius: 12))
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
        ProfileForm(isOnboarding: true, initial: Profile(displayName: model.account?.name))
    }
}

struct ProfileForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let isOnboarding: Bool
    @State private var p: Profile
    @State private var ageText: String
    @State private var bodyweightText: String
    @State private var error: String?

    init(isOnboarding: Bool, initial: Profile) {
        self.isOnboarding = isOnboarding
        _p = State(initialValue: initial)
        _ageText = State(initialValue: initial.age.map(String.init) ?? "")
        _bodyweightText = State(initialValue: initial.bodyweightKg.map { Units.num($0) } ?? "")
    }

    private var splitText: String {
        p.daysPerWeek <= 3 ? tr("Full-body sessions") : (p.daysPerWeek == 4 ? tr("Upper / lower split") : tr("Push / pull / legs split"))
    }

    var body: some View {
        Form {
            if isOnboarding {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        StepHeader(step: 4, title: tr("Your details"))
                        Text((p.displayName.map { tr("Hi {0}! ", $0) } ?? "") +
                             tr("Last step. Tell your coach a little about you and your training so it can build today's workout."))
                            .font(Typo.body)
                    }
                    .padding(.vertical, 6)
                }
            }

            Section(tr("Your name")) {
                TextField(tr("Your name"), text: Binding(get: { p.displayName ?? "" }, set: { p.displayName = $0 }))
                    .textContentType(.givenName)
            }

            Section(tr("Main goal")) {
                Picker(tr("Main goal"), selection: $p.goal) {
                    ForEach(Goal.allCases, id: \.self) { g in
                        VStack(alignment: .leading) {
                            Text(g.label)
                            Text(g.blurb).font(.footnote).foregroundStyle(.secondary)
                        }.tag(g)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section(tr("Experience")) {
                Picker(tr("Experience"), selection: $p.experience) {
                    ForEach(Experience.allCases, id: \.self) { e in
                        VStack(alignment: .leading) {
                            Text(e.label)
                            Text(e.blurb).font(.footnote).foregroundStyle(.secondary)
                        }.tag(e)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section {
                Stepper(tr("Training days per week: {0}", p.daysPerWeek), value: $p.daysPerWeek, in: 2...6)
                Text(splitText).font(.footnote).foregroundStyle(.secondary)
            }

            Section(tr("Equipment")) {
                Picker(tr("Equipment"), selection: $p.equipment) {
                    ForEach(Equipment.allCases, id: \.self) { e in
                        VStack(alignment: .leading) {
                            Text(e.label)
                            Text(e.blurb).font(.footnote).foregroundStyle(.secondary)
                        }.tag(e)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section(tr("Weight units")) {
                Picker(tr("Weight units"), selection: $p.useLbs) {
                    Text(tr("Kilograms (kg)")).tag(false)
                    Text(tr("Pounds (lb)")).tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: p.useLbs) { old, new in
                    // Keep the typed bodyweight meaning the same thing in the new unit.
                    Units.lbs = old
                    let kg = Double(bodyweightText.replacingOccurrences(of: ",", with: ".")).map { Units.fromDisplay($0) }
                    Units.lbs = new
                    if let kg { bodyweightText = Units.num(kg) }
                }
            }

            Section {
                Picker(tr("Sex"), selection: Binding(get: { p.sex ?? "" }, set: { p.sex = $0.isEmpty ? nil : $0 })) {
                    Text(tr("Prefer not to say")).tag("")
                    Text(tr("Male")).tag("M")
                    Text(tr("Female")).tag("F")
                }
                TextField(tr("Age"), text: $ageText).keyboardType(.numberPad)
                TextField(tr("Bodyweight ({0})", p.useLbs ? "lb" : "kg"), text: $bodyweightText).keyboardType(.decimalPad)
            } header: {
                Text(tr("About you (optional)"))
            } footer: {
                Text(tr("Lets the coach suggest your first weights instead of asking you to guess. Stays on this iPhone."))
            }

            if let error {
                Section { Text(error).foregroundStyle(Brand.down) }
            }

            Section {
                PrimaryButton(title: isOnboarding ? tr("Build my first plan") : tr("Save")) { save() }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }
        .font(Typo.body)
        .navigationTitle(isOnboarding ? "" : tr("Training settings"))
        .onAppear { Units.lbs = p.useLbs }
    }

    private func save() {
        let name = (p.displayName ?? "").trimmingCharacters(in: .whitespaces)
        if name.isEmpty { error = tr("Please enter your name."); return }
        var out = p
        out.displayName = name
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
        model.saveProfile(out)
        if !isOnboarding { dismiss() }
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
