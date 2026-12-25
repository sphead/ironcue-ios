# Legal & store checklist before public launch

This is a practical checklist, not legal advice. Items marked ⚖️ need a lawyer.

## Must do
- [ ] ⚖️ **Lawyer review** of `terms-of-use.md`, `privacy-policy.md`, `health-and-safety.md` (a Québec-licensed lawyer;
      add one for each other market you target, e.g. the US). Note: under the Québec Civil Code a business generally
      cannot exclude liability for bodily injury it causes, so clear warnings + safe design matter more than waiver wording.
- [ ] Fill in placeholders in `app/.../legal/LegalText.kt`: owner name, contact email, privacy policy URL. Bump `VERSION`
      after any material change (users re-accept automatically).
- [ ] **French version** of the whole app, terms and privacy policy (Québec Charter of the French Language / Bill 96).
- [ ] **Host the privacy policy** at a public, non-PDF URL (e.g. GitHub Pages) and add it in Play Console.
- [ ] Play Console: **Data safety** form (data stays on device; optional Google sign-in shares name/email/photo with the app;
      no sharing; deletion available in-app), **Health apps declaration**, **content rating**, **target audience 18+**.
- [ ] Play Console: **account deletion** web link (a simple page explaining Settings → Delete all my data, plus your contact email).
- [ ] ⚖️ Consider **incorporating** (limits personal liability) and **liability insurance** (product / errors and omissions)
      before charging money or marketing widely.

## Already built into the app (v0.5)
- Health and safety notice + Terms + Privacy + 18+ confirmation, required before first use and re-asked when terms change
  (version and time of acceptance stored).
- Pre-exercise health check (8 questions, our own wording). Any "yes" → recommend medical clearance, user must acknowledge;
  a reminder then stays on the Coach screen. Answers are not stored, only the outcome.
- "When to stop" safety info one tap away during every workout; spotter/safety-arm reminder on heavy barbell lifts.
- "Avoid an area today" (replaced pain mode in v0.7): session-only, no pain scores, nothing stored; always points to a health professional.
- Starting weights are deliberately conservative and labelled as estimates; the user chooses the weight.
- No medical claims; no ads, analytics or servers; all data on device.
- Account → Delete account and all data (in-app deletion), Terms, Privacy, When to stop, Retake health check.

## Don't
- Don't market Ironcue as treating, preventing or rehabilitating injuries or conditions (that drifts toward a medical device).
- Steps: Play Console health apps form must list READ_STEPS (shown to the user only, never sent); App Store privacy: steps stay on the phone, so not "collected".
- Don't add nutrition/medical advice, minors, or Health Connect without revisiting the policies above.
