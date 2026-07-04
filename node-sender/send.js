// ============================================================================
// send.js — Send ONE WhatsApp message headlessly via the linked-device session.
// ----------------------------------------------------------------------------
// Usage:  node send.js <phone_digits> <message text...>
//   e.g.  node send.js 918825996299 "Good morning, Amma."
//
// Requires a session created once with login.js (stored in ./auth). Works with
// no screen / while the Mac is locked, because it talks to WhatsApp over the
// network as a linked device — it does NOT drive the WhatsApp desktop app.
//
// It reconnects automatically on transient/"restart required" closes (which
// WhatsApp triggers right after first pairing), up to a few attempts.
//
// Exit codes: 0 = sent, non-zero = failure (printed to stderr).
// ============================================================================

const path = require("path");
const fs = require("fs");
const makeWASocket = require("@whiskeysockets/baileys").default;
const { useMultiFileAuthState, DisconnectReason } = require("@whiskeysockets/baileys");
const pino = require("pino");

const AUTH_DIR = path.join(__dirname, "auth");
const ATTEMPT_TIMEOUT_MS = 50000;
const MAX_ATTEMPTS = 3;
// WhatsApp allows only one active socket per linked device. After a socket
// closes, the server takes a few seconds to release it; reconnecting too fast
// triggers a 440 "conflict". Back off generously between attempts.
const RETRY_BACKOFF_MS = 7000;

function fail(msg) {
  console.error(msg);
  process.exit(1);
}

// One connection attempt. Resolves with a status string:
//   "sent"      -> message delivered to the server, we're done
//   "retry"     -> transient close/timeout; caller should try again
//   "qr"        -> session invalid (server asked to re-pair)
//   "loggedout" -> device was unlinked
function attempt(state, saveCreds, phone, message) {
  return new Promise((resolve) => {
    let settled = false;
    const done = (status) => {
      if (settled) return;
      settled = true;
      try { sock.end(); } catch (_) {}
      resolve(status);
    };

    const sock = makeWASocket({
      auth: state,
      logger: pino({ level: "silent" }),
      browser: ["WhatsApp Daily Messages", "Chrome", "1.0.0"],
      markOnlineOnConnect: false,
    });

    sock.ev.on("creds.update", saveCreds);

    const timer = setTimeout(() => done("retry"), ATTEMPT_TIMEOUT_MS);

    sock.ev.on("connection.update", async (update) => {
      const { connection, qr, lastDisconnect } = update;

      if (qr) {
        clearTimeout(timer);
        return done("qr");
      }

      if (connection === "open") {
        try {
          const jid = phone + "@s.whatsapp.net";
          const results = await sock.onWhatsApp(jid);
          if (!results || !results[0] || !results[0].exists) {
            clearTimeout(timer);
            console.error("ERROR: +" + phone + " is not registered on WhatsApp.");
            return done("fatal");
          }
          const target = results[0].jid || jid;
          await sock.sendMessage(target, { text: message });
          // brief flush before tearing down
          await new Promise((r) => setTimeout(r, 1500));
          clearTimeout(timer);
          return done("sent");
        } catch (e) {
          clearTimeout(timer);
          console.error("ERROR: send failed: " + (e && e.message ? e.message : e));
          return done("retry");
        }
      }

      if (connection === "close") {
        const code = lastDisconnect && lastDisconnect.error && lastDisconnect.error.output
          ? lastDisconnect.error.output.statusCode
          : undefined;
        clearTimeout(timer);
        if (code === DisconnectReason.loggedOut) return done("loggedout");
        return done("retry");
      }
    });
  });
}

async function main() {
  const phoneRaw = process.argv[2] || "";
  const message = process.argv.slice(3).join(" ");
  const phone = String(phoneRaw).replace(/\D/g, "");

  if (!phone) fail("ERROR: missing phone number argument.");
  if (!message) fail("ERROR: missing message text argument.");
  if (!fs.existsSync(path.join(AUTH_DIR, "creds.json"))) {
    fail("ERROR: not logged in. Run `npm run login` in node-sender/ first.");
  }

  const { state, saveCreds } = await useMultiFileAuthState(AUTH_DIR);

  for (let i = 1; i <= MAX_ATTEMPTS; i++) {
    const status = await attempt(state, saveCreds, phone, message);
    if (status === "sent") {
      console.log("OK: sent to +" + phone);
      process.exit(0);
    }
    if (status === "loggedout") fail("ERROR: logged out. Run `npm run login` again.");
    if (status === "qr") fail("ERROR: session invalid (got a QR). Run `npm run login` again.");
    if (status === "fatal") process.exit(1);
    // status === "retry": back off (let the server release the old socket)
    if (i < MAX_ATTEMPTS) await new Promise((r) => setTimeout(r, RETRY_BACKOFF_MS));
  }

  fail("ERROR: could not connect/send after " + MAX_ATTEMPTS + " attempts.");
}

main().catch((err) => fail("ERROR: " + (err && err.message ? err.message : err)));
