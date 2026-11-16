/**
 * Grants the first admin.
 *
 * Usage: npx ts-node src/scripts/bootstrap-admin.ts <email> [--force]
 *
 * Credentials come from Application Default Credentials, so either of:
 *   - `gcloud auth application-default login` (project owner, no key file), or
 *   - GOOGLE_APPLICATION_CREDENTIALS=path/to/sa.json
 * The project id is taken from GOOGLE_CLOUD_PROJECT / GCLOUD_PROJECT, else
 * from the `default` alias in ../.firebaserc.
 * The target account must have a verified email unless --force is passed.
 */
import * as fs from "fs";
import * as path from "path";
import * as admin from "firebase-admin";

function resolveProjectId(): string | undefined {
  const fromEnv = process.env.GOOGLE_CLOUD_PROJECT ?? process.env.GCLOUD_PROJECT;
  if (fromEnv) return fromEnv;
  const rc = path.resolve(__dirname, "../../../.firebaserc");
  if (!fs.existsSync(rc)) return undefined;
  const parsed = JSON.parse(fs.readFileSync(rc, "utf8")) as {
    projects?: Record<string, string>;
  };
  return parsed.projects?.default;
}

async function main() {
  const args = process.argv.slice(2);
  const force = args.includes("--force");
  const email = args.find((a) => !a.startsWith("--"));
  if (!email) {
    console.error("Usage: bootstrap-admin.ts <email> [--force]");
    process.exit(1);
  }
  const projectId = resolveProjectId();
  if (!projectId) {
    console.error(
      "Cannot determine the project id. Set GOOGLE_CLOUD_PROJECT or run " +
        "`firebase use --add` so .firebaserc has a default alias.",
    );
    process.exit(1);
  }
  // User ADC (gcloud login) needs a quota project for identitytoolkit;
  // google-auth-library reads this env var. A key file ignores it.
  process.env.GOOGLE_CLOUD_QUOTA_PROJECT ??= projectId;
  admin.initializeApp({ projectId });
  const user = await admin.auth().getUserByEmail(email);
  console.log(`Project: ${projectId}`);
  console.log(`Target:  ${user.email} (uid ${user.uid}), emailVerified=${user.emailVerified}`);

  if (!user.emailVerified && !force) {
    console.error(
      "Refusing: the account's email is not verified, so anyone who registered " +
        "that address could become admin. Verify the email or pass --force.",
    );
    process.exit(1);
  }
  if (!user.emailVerified) console.warn("WARNING: --force used with an unverified email.");

  await admin
    .auth()
    .setCustomUserClaims(user.uid, { ...(user.customClaims ?? {}), admin: true });
  await admin
    .firestore()
    .collection("users")
    .doc(user.uid)
    .set({ role: "admin" }, { merge: true });
  console.log(`Granted admin to ${email} (${user.uid}). Sign out/in to refresh the token.`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
