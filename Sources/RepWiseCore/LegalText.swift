import Foundation

/// In-app legal and safety text (iOS edition of LegalText.kt).
///
/// DRAFT: NOT reviewed by a lawyer. Have a lawyer licensed in Québec (and every market you launch in)
/// review it before public release. Placeholders in [BRACKETS] must be filled in.
/// Bump `version` whenever the text materially changes: users are asked to accept again.
public enum LegalText {
    public static let version = "2026-12-20"
    public static let minAge = 18
    public static let owner = "Seemant Kumar Chandel"
    public static let contact = "support@ironcue.app"
    public static let privacyURL = "https://ironcue.app/privacy/"

    public static var healthSafetySummary: [(title: String, body: String)] { [
        (tr("Ironcue is not medical advice."), tr("It's a training log and workout planner. It doesn't diagnose, treat or prevent any condition, and it doesn't replace a doctor, physiotherapist or qualified coach.")),
        (tr("Check with a doctor first."), tr("Talk to a doctor before starting or changing an exercise program, especially if you have a heart, lung, joint or other health condition, take medication, are pregnant or recently gave birth, have had surgery or an injury, or haven't exercised in a long time.")),
        (tr("Weights are suggestions, not instructions."), tr("The coach's numbers are estimates from your logs and from general data about other people. They can be wrong. You decide what's safe for you. Start lighter if unsure.")),
        (tr("Lifting has real risks."), tr("Strength training can cause injury, including strains, joint injury, fractures, and in rare cases serious or fatal events. Use good technique, a safe space, proper equipment, and safety arms or a spotter for heavy barbell lifts.")),
        (tr("Stop immediately if something feels wrong."), tr("Stop if you feel chest pain or pressure, dizziness, fainting, unusual shortness of breath, an irregular heartbeat, or sharp or worsening pain. In an emergency, call 911 (or your local emergency number).")),
        (tr("Ironcue can't assess pain or injuries."), tr("\"Avoid an area today\" only leaves exercises out of one session; it is not treatment or a diagnosis. Pain that is sharp, sudden, spreading, or lasts more than a few days should be checked by a health professional.")),
    ] }

    static let termsEn = """
Ironcue Terms of Use (version \(version)). DRAFT, pending legal review.

1. Who we are. Ironcue is provided by \(owner) ("we"). Contact: \(contact).

2. Eligibility. You must be at least \(minAge) years old to use Ironcue.

3. What Ironcue is. Ironcue is a workout log and planner that suggests exercises, sets, repetitions and weights based on the information you enter. It is provided for general fitness and informational purposes only. It is not a medical device and does not provide medical, physiotherapy or nutritional advice, diagnosis or treatment.

4. Your responsibility. You are responsible for deciding whether, how and how much to exercise. Consult a physician before starting or changing any exercise program. Suggestions in the app are estimates that may be inaccurate for you; use your own judgment, start conservatively, use proper technique and safety equipment, and stop if you feel pain or unwell.

5. Risks. Physical exercise, including strength training, carries inherent risks of injury, illness and, in rare cases, death. By using Ironcue, you acknowledge these risks and choose to exercise voluntarily.

6. Limitation of liability. To the maximum extent permitted by applicable law, Ironcue is provided "as is" without warranties of any kind, and we are not liable for indirect, incidental or consequential damages arising from your use of the app. Nothing in these terms excludes or limits liability that cannot be excluded or limited under applicable law (including, in Québec, liability for bodily or moral injury caused to another, and the rights of consumers under the Consumer Protection Act).

7. Your data. How we handle your information is described in the Privacy Policy.

8. Changes. We may update these terms. If the changes are material, the app will ask you to accept them again.

9. Governing law. These terms are governed by the laws of the Province of Québec and the federal laws of Canada applicable there, without limiting any consumer protection rights you have where you live.

10. Community rules. If you use the public profile, feed or share links, you must not post anything offensive, sexual, hateful, harassing, threatening, misleading or dangerous, other people's personal information, advertising or links. We have zero tolerance for objectionable content or abusive users. You can report any post or profile and block anyone. We review reports within 24 hours and may remove content or ban accounts without notice. You're responsible for what you post. Lifetime Pro is a one-time purchase that gives Pro for as long as Ironcue offers Pro, on the account you bought it with. Ironcue Pro may include a free trial (for example 1 week) for new subscribers, offered by the store; unless you cancel before it ends, it becomes a paid subscription. Invite rewards: a friend who qualifies gets one reward, and you get rewards when the 1st, 3rd and 6th person you invited qualifies (nothing more after the 6th). Founding members: the first 100 accounts that finish 2 qualifying workouts on 2 different days get one reward; deleting the account doesn't free the spot. If you subscribe while launch prices are on and stay subscribed without a break, we intend to keep you on that price when prices go up, as the store allows. Rewards have no cash value, can't be sold or transferred, are redeemed in the store under its terms and may expire; we may withhold or cancel rewards obtained with fake accounts, faked workouts or other abuse. The official Ironcue account's tips are general fitness information, not medical or professional advice.
"""

    static let privacyEn = """
Ironcue Privacy Policy (version \(version)). DRAFT, pending legal review.

Who is responsible: \(owner), contact \(contact) (person in charge of the protection of personal information).

What Ironcue stores, and where. Everything you enter stays on your phone, in the app's private storage:
- Your training profile (goal, experience, training days, equipment, units, and optionally sex, age and bodyweight).
- The bodyweight, body fat and measurements you log on the Body screen.
- Your workouts, sets, repetitions, weights and effort ratings.
- Your "too heavy / too light" feedback on suggested weights.
Body areas you choose to avoid for a session are kept only in memory for that session and are never saved.
- Whether you completed the health check and accepted these terms (not your individual answers).

Without an account, nothing you log leaves your phone. If you sign in, your training data is backed up to your Ironcue account (you can turn backup off); health-check answers are never sent. We do not sell your data, do not show ads, and do not use third-party analytics or tracking SDKs. Only if you agree, the app sends anonymous usage numbers (a random install ID, the days you use the app and how many workouts you finish) and crash reports; turn this off any time in Account → App.

Purchases and notifications. Ironcue Pro is sold through the App Store, which processes the payment; we never see your card details. If you're signed in, the app also asks our server whether your Ironcue account has Pro (for example, bought on Android). Reminders, the weekly recap and the rest-timer alert are scheduled on your phone and can be turned off in Account → Notifications. The home-screen widget shows today's workout and your weekly goal.

Apple Health (optional). If you turn it on in Account, Ironcue saves your finished workouts and bodyweight to Apple Health. Ironcue reads nothing from it, except your runs and rides if you turn on "Count runs and rides" (see Training now with friends). What's saved there is governed by Apple Health's own settings and terms, and you can remove access at any time.

Sign in with Apple (optional). If you sign in with Apple, Apple shares a user identifier and, if you choose, your name and email address (which may be a private relay address). The app sends them, with Apple's sign-in token, to our server (api.ironcue.app), which checks the token with Apple and creates your Ironcue account. The server stores your name, email address, Apple's identifier for your account and a record of each sign-in (date, expiry and device type; the sign-in key is stored only in hashed form), and which version of these terms you accepted and when (so a reinstall doesn't ask again). Backup (on while you're signed in; turn it off in Account → Backup): the app backs up your training profile (including sex, age and bodyweight if you entered them), workouts, your own programs and exercises, weight feedback and a list of what you deleted, so you can restore them on a new or reinstalled iPhone, or on Android. It isn't used for anything else. Turning backup off stops new backups; deleting your account removes what's stored. Your body log, health-check answers, Apple Health data and notification settings are not backed up: they stay on your phone. The server is hosted for us by Cloudflare, and this data may be stored outside Québec and Canada, including in the United States. Sign-ins expire after 180 days. Your account is kept until you delete it with Account → Delete account and all data, or by emailing \(contact), or until it hasn't been used for 2 years: then we delete it and everything linked to it (unless a store subscription on it is still active). Apple's own privacy policy applies to your Apple Account.

Training partners and crews (optional). You can train in a crew of up to 3 people for free, or up to 6 if the crew's owner has Ironcue Pro; members never pay. You join with an invite link or code that works for 7 days. Everyone in the crew can see each member's name, a summary of each workout they finish while in the crew (title, date, duration, number of sets, total weight lifted, best set per exercise and new records; you can turn this off with "Share my workouts with the crew") and the crew's weekly goal. Your body log, training profile and health information are never shared. If you train together live, the sets you log (exercise, set number, weight and reps), rest timers, finishing and cheers are sent to the others in the session as they happen; they're kept on our server only for that session and erased automatically within 12 hours. If your crew syncs programs, the shared training days and split are kept with the crew. For the fair fight, your phone sends a monthly score (your average % improvement, how many lifts were compared and how many workouts you did), not your weights. You can leave at any time in the Together tab, and the crew's owner can remove members; leaving or being removed deletes your shared summaries and scores, and a crew that drops to one person closes. If the owner leaves, the longest-standing member becomes the owner.

Training now with friends (optional, off unless you turn it on). Friends are people you follow who follow you back, and people in your crew. If you choose who can see you (all friends or close friends only), then while you do a workout those friends can see that you're training, its title and its exercises, and ask to join; you accept or decline. We don't store your location or gym for this and keep no history of when you train: the session is deleted when you finish, or after 6 hours at most. People in a session see each other's sets live, as in a crew session. If you turn on alerts, we notify you when a friend starts (at most one alert per friend per day, never at night in your time zone). To send notifications (alerts and requests to join) we keep a push token for your phone, its time zone, and which alerts were sent in the last 2 days; they go through Apple Push Notification service and contain only a friend's display name and what happened. You can make anyone a close friend, block or report them, and go invisible for one workout. If you turn on "Count runs and rides" for your crew, Ironcue reads your running and cycling workouts from Apple Health (time and distance only) and shares them with your crew as a summary.

Public profile and feed (optional, off unless you turn it on). If you create a public profile, anyone using Ironcue can see your username, display name, the workouts you choose to post (title, date, duration, number of sets, total weight lifted, best set per exercise, new records) and an optional caption of up to 140 characters, plus who follows you and how many likes your posts get. Nothing is posted automatically: you choose each post. We keep your posts, follows, likes, blocks and reports with your account. Reports are reviewed by us and may lead to a post being removed or a profile being banned. Turning the public profile off deletes your profile, posts, likes, follows, board numbers and challenge entries.

Search, suggestions, boards and challenges (optional). With a public profile you choose whether to show up in search and suggestions (on unless you turn it off), whether to show your program, and whether to appear on boards (off unless you turn it on). To suggest people and rank boards, the app sends us small totals, never your workout log: your level, weekly goal, streak of weeks on goal, 30-day strength change, number of workouts in the last 30 days, experience level, program and the weekdays you usually train. Training days are used only for matching and are never shown to anyone. Your streak and strength change are kept only while "Show me on boards" is on, and turning any of these choices off deletes what it allowed. If you add a gym, its name is shown on your profile and stored encrypted on our server, with a keyed fingerprint to match people at the same gym; we never use your location. If you join a monthly challenge, we keep your count for that month (workouts, sets or records). Posts also include the sets and reps of each exercise (so others can copy the workout), the change since your last similar workout, and sets per main muscle. Your phone checks for new activity (followers, likes, challenge badges) a few times a day while you're signed in. Deleting a workout in the app also deletes its post. You can turn off "Let people copy my workouts"; others then don't receive the sets and reps of your posts.

Official Ironcue account. The Ironcue team posts announcements and a weekly training tip from an account marked with a checkmark. When you create a public profile it may be suggested first; following it works like following anyone else, and you can unfollow it at any time.

Invite friends and founding members (optional). When you're signed in, you have a personal invite code you can share. If someone creates a new Ironcue account and enters your code within 7 days of signing up, we link their account to yours. At most a few new accounts can use one code per day. Until they qualify (and, while founding-member spots are left, until an account qualifies for one), each workout started and finished in the app is timed by our server: we store the start and end time and the number of completed sets, never the exercises or weights. This lets us check for 2 workouts on 2 different days of at least 20 minutes and 6 sets each. Timings of workouts that are never finished are erased within a day. When the invite qualifies, your friend can get a code for 2 weeks of Pro, and you get codes when the 1st, 3rd and 6th person you invited qualifies (2 weeks, 1 month and 3 months of Pro). The first 100 accounts to qualify become founding members: they get a code for 3 months of Pro and a Founding member badge (with its number) on their Community profile. Codes are redeemed in the App Store under its terms; we keep which code went to which account so each reward is given only once. The person who invited you sees only how many people joined with their code and how many qualified, never who. These records are deleted with your account.

Shared routines. When you share a routine or program, its name, exercises, sets and reps are stored under a short link that anyone with the link can open, along with your display name if you have a public profile. Links are deleted with your account.

On-device estimates. Starting-weight suggestions are calculated on your phone by a small model built from public, anonymous powerlifting competition results (OpenPowerlifting). Your data is not sent anywhere to do this.

Your choices and rights. You can view and change your information in the Account tab. You can delete everything Ironcue stores at any time with Account → Your data → Delete account and all data, which also signs you out. Uninstalling the app also removes it. You can download a copy of your workouts at any time with Account → Export my workouts (CSV). Workout summary images are created and shared only when you tap Share, and go only to the app you choose. You may contact us at \(contact) to exercise your rights of access, correction or deletion under applicable law (including Québec's Act respecting the protection of personal information in the private sector).

Security. Data is kept in the app's private storage, which other apps cannot read. iCloud or computer backups you enable may include app data, under Apple's terms.

Children. Ironcue is not intended for anyone under \(minAge).

Changes. We'll update this policy if our practices change (for example, if cloud backup is added) and ask you to review it in the app.
"""

    /// Terms in the phone's language. French and Spanish are drafts pending professional legal translation.
    public static var terms: String {
        switch I18n.lang {
        case "fr": return LegalTextIntl.termsFr
        case "es": return LegalTextIntl.termsEs
        default: return termsEn
        }
    }

    public static var privacy: String {
        switch I18n.lang {
        case "fr": return LegalTextIntl.privacyFr
        case "es": return LegalTextIntl.privacyEs
        default: return privacyEn
        }
    }

    /// Our own wording. Any "yes" → recommend medical clearance before training.
    /// The same screening as healthQuestions, as statements for the one-question health check.
    public static var healthSigns: [String] { [
        tr("A heart condition or high blood pressure diagnosed by a doctor"),
        tr("Chest pain or pressure at rest, in daily life or when you exercise"),
        tr("Losing balance from dizziness, or fainting, in the last 12 months"),
        tr("Another long-term condition, such as diabetes, lung disease, or a bone or joint condition"),
        tr("Prescription medication for a long-term condition"),
        tr("A current injury or pain, or surgery in the last 6 months"),
        tr("Pregnancy, or giving birth in the last 6 months"),
        tr("A doctor said you should only do medically supervised exercise"),
    ] }

    public static var healthQuestions: [String] { [
        tr("Has a doctor ever said you have a heart condition or high blood pressure?"),
        tr("Do you get chest pain or pressure at rest, during daily activities, or when you exercise?"),
        tr("Have you lost balance because of dizziness, or lost consciousness, in the last 12 months?"),
        tr("Have you been diagnosed with another long-term condition (for example diabetes, lung disease, or a condition affecting your bones or joints)?"),
        tr("Do you take prescription medication for a long-term condition?"),
        tr("Do you have a current injury or pain, or have you had surgery in the last 6 months?"),
        tr("Are you pregnant, or have you given birth in the last 6 months?"),
        tr("Has a doctor ever said you should only do medically supervised exercise?"),
    ] }

    public static var stopSigns: String { tr("Stop right away and rest if you feel chest pain or pressure, dizziness or light-headedness, unusual shortness of breath, a racing or irregular heartbeat, nausea, or sharp, sudden or spreading pain. If symptoms don't settle quickly, or chest pain lasts more than a few minutes, call 911 (or your local emergency number).") }

    public static var spotter: String { tr("Heavy barbell lift: use safety arms, pins or a spotter.") }
}
