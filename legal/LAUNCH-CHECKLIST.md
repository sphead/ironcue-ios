# Legal and store checklist before public launch

A practical checklist, not legal advice. Items marked ⚖️ need a lawyer. Same file in the Android and iPhone repos.
The Terms and Privacy Policy live in the website repo (`legal_pages.py`, `legal_es.py`); the apps copy them with `shared/i18n/legal_sync.py`.

## Done
- [x] Terms, Privacy Policy and health notice in English, French and Spanish, in the apps and on the website.
- [x] Privacy policy, support and account-deletion pages on the public website.
- [x] Deleting the account in the app also deletes everything on the server.
- [x] Reporting, blocking, and review of reported posts, comments and photos.
- [x] Health check, "When to stop", conservative first weights, 18+ confirmation.

## To do
- [ ] ⚖️ Lawyer reviews the Terms, Privacy Policy and health notice (Québec-licensed; one more for each other market targeted).
- [ ] ⚖️ Business registration, name and trademark search, liability insurance.
- [ ] A French speaker proofreads the app and the legal pages.
- [ ] A certified trainer checks the exercise instructions and the coach's limits.
- [ ] Google Play: closed test (12 testers for 14 days), data safety, health apps, content rating, target audience 18+.
- [ ] App Store: privacy answers, age rating, HealthKit review notes, a review account.
- [ ] Store plans: check Pro prices, and that a plan that isn't sold any more is switched off.
- [ ] Remove the Testing group (last step, just before release).
- [ ] From April 2027 Apple needs builds made with the iOS 27 SDK.

## What to answer in the store forms
The app **does** use a server. Don't answer "no data collected".
- Without signing in, workouts stay on the phone.
- Signed in: name, email, account id, optional photo, posts, comments, crews, results used for boards, proof of purchase,
  push address, and a workout backup only if the person chooses it.
- Usage numbers and crash reports only if the person says yes. No ads, no selling, no tracking across apps.
- Steps are shown to the person only and are never sent, so they are not "collected".
- Runs and rides: if the person turns on "Count runs and rides", time and distance are sent and shown to their crew.
  Answer yes for fitness data (optional, for app features, linked to the account).
  Google's health form must still list READ_STEPS.
- Encrypted in transit: yes. Deletion: in the app and through the website page.

## Don't
- Don't market Ironcue as treating, preventing or rehabilitating injuries or conditions (that drifts toward a medical device).
- Don't add nutrition or medical advice, users under 18, or a new kind of health data without revisiting the policies.
