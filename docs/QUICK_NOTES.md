# Zonix Admin quick notes

Short cheat sheet for running and building the admin portal.

---

## 1. The three environments

| | **Dev** | **QA** | **Prod** (live) |
|---|---|---|---|
| Used for | Writing and trying code | Testing before release | The real portal |
| Firebase project | zonix-pos-dev | zonix-pos-qa | zonix-93c4a |
| Supabase project | zonix-devqa (shared) | zonix-devqa (shared) | Zonix-pos |
| Settings file | `.env.dev` | `.env.qa` | `.env` |
| Android app name | Zonix Admin Dev | Zonix Admin QA | zonixweb |
| Android package | com.example.zonixweb.dev | com.example.zonixweb.qa | com.example.zonixweb |

Web runs on all three. iOS, macOS and Windows stay **prod only**, as before.

**Golden rule:** use **Dev** every day. Only touch **Prod** when releasing.

---

## 2. Run it

Easiest: in VS Code pick one of these from the run menu:

- **Admin Web Dev** / **Admin Web QA** / **Admin Web Prod**
- **Admin Android Dev** / **Admin Android QA** / **Admin Android Prod**

Or in the terminal:

```
./scripts/zonix_web.sh web dev
./scripts/zonix_web.sh web qa
./scripts/zonix_web.sh web prod
```

Running with no settings at all (`flutter run -d chrome`) is **prod**, the same as before.

---

## 3. Build

### Web portal

```
./scripts/zonix_web.sh build dev
./scripts/zonix_web.sh build qa
./scripts/zonix_web.sh build prod    # asks you to type prod
```

The site ends up in `dist/web-dev`, `dist/web-qa` or `dist/web-prod`.
Upload the contents of that folder to the matching hosting.

### Android admin app

```
./scripts/zonix_web.sh apk dev
./scripts/zonix_web.sh apk qa
./scripts/zonix_web.sh apk prod      # asks you to type prod
```

The APK ends up in `dist/`. Dev and QA APKs contain an App Check test token:
give them only to your own team.

---

## 4. First admin in a new environment (dev or qa)

1. Run **Admin Web Dev** (or QA).
2. The portal shows the one-time **sign up** screen. Create your admin account.
3. The portal is ready for Firestore features (shops, billing, app version, ...).
4. For Supabase features (contact requests, support chat, product images), the
   admin also needs the Supabase role claim. See section 6.

---

## 5. App Check

| | Dev | QA | Prod |
|---|---|---|---|
| Web | Not used (as before) | Not used | Not used |
| Android | Play Integrity + debug token | Play Integrity + debug token | Play Integrity |
| Debug token | in `.env.dev` | in `.env.qa` | none |
| Enforce | **Off** | **Off** | Off |

Never put a test token in a prod build.

---

## 6. Supabase admin access in dev / qa

Supabase only trusts an admin who has the `role: authenticated` claim and is
listed in `platform_admins`.

1. Firebase console → project **zonix-pos-dev** (or qa) → Project settings →
   Service accounts → **Generate new private key**. Save the file outside the repo.
2. Find your admin's UID: Firebase console → Authentication → Users.
3. Run:

   ```
   cd tool
   npm install
   node set_supabase_role_claim.js /path/to/service-account.json <ADMIN_UID>
   ```

4. Ask Claude (or use the Supabase SQL editor on **zonix-devqa**) to add the UID
   to `public.platform_admins`.
5. Sign out of the portal and sign in again.

Delete the downloaded service-account file when you are done.

---

## 7. Back these up (not in git, on purpose)

- `.env` (prod Supabase settings)
- `.env.dev` and `.env.qa` (dev/qa settings and App Check tokens)

Check what is present with:

```
./scripts/zonix_web.sh status
```

---

## 8. Quick fixes

| Problem | Fix |
|---|---|
| "`.env` is missing" | Restore it, or copy `.env.example` and fill in the prod Supabase URL and key |
| "`.env.dev` is missing" | Restore it from your backup |
| "Missing SUPABASE_URL for dev" | You ran dev without `--dart-define-from-file=.env.dev`. Use the VS Code entry or the script |
| Portal opened prod by mistake | No settings means **prod**. Use **Admin Web Dev** |
