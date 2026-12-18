# Google Play "Data safety" form: suggested answers

These follow how the app works today. Google's form changes from time to time,
so read each question and check these answers still fit. This is guidance,
not legal advice.

## Data collection and security

| Question | Answer | Why |
|---|---|---|
| Does your app collect or share any of the required user data types? | **Yes** | Only because of the optional ad SDK (AdMob). Diary content is never collected. |
| Is all user data collected by your app encrypted in transit? | **Yes** | AdMob and Google APIs use HTTPS. |
| Do you provide a way for users to request that their data is deleted? | **Yes** | Settings › Delete my vault for good (on the phone and in their Drive). |

## Data types

Diary content (text, audio, photos, videos) stays on the device or in the
user's **own** Google Drive, and is never sent to you. Google's guidance treats
data that stays on-device, or that only the user can access, as **not
collected**. So do **not** declare these.

Declare for **AdMob** (only when the user chooses to watch an ad):

| Data type | Collected | Shared | Purpose | Optional? |
|---|---|---|---|---|
| Device or other IDs (advertising ID) | Yes | Yes (Google) | Advertising or marketing, Fraud prevention | Yes: only when the user taps "Watch an ad" |
| App interactions / diagnostics (as AdMob documents) | Yes | Yes (Google) | Advertising, Analytics | Yes |
| Approximate location (from IP) | Check Google's current AdMob guidance | | Advertising | Yes |

Google publishes the exact AdMob disclosures here; copy them from the current
version: https://developers.google.com/admob/android/privacy/play-data-disclosure

## Other parts of the Play Console

- **Ads:** "Yes, my app contains ads."
- **Target audience:** 13+ (not designed for children).
- **Privacy policy URL:** publish `docs/privacy-policy.md` (see below) and paste its link.
- **App access:** "All functionality is available without special access." (No login. Reviewers need a phone with a fingerprint, or see the note below.)

### Publishing the privacy policy for free

1. In the GitHub repository: **Settings › Pages**.
2. Source: **Deploy from a branch**, Branch: **main**, Folder: **/docs**. Save.
3. After a minute the policy is at
   `https://imaginedev97.github.io/one-line-a-day/privacy-policy`
4. Put that link in the Play Console, and fill in the contact email in the policy first.

### Note for Play reviewers (App access section)

"The app opens with the device fingerprint. On a device without a fingerprint,
the setup screen explains how to add one. No account or login is required."
