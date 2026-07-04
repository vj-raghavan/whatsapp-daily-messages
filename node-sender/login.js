// ============================================================================
// login.js — One-time pairing for the headless WhatsApp sender.
// ----------------------------------------------------------------------------
// Run this ONCE (`npm run login` or `node login.js`). It shows a QR code.
// On your phone: WhatsApp > Settings > Linked Devices > Link a Device, and
// scan the QR. After it says "Linked successfully", the session is saved in
// ./auth and the scheduled sender can run on its own (no screen needed).
//
// WhatsApp triggers a "restart required" right after the first scan; this
// script reconnects automatically to finish registering the device.
//
// Your phone must come online at least once every ~14 days or WhatsApp will
// unlink this device and you'll need to run login again.
// ============================================================================

const path = require("path");
const fs = require("fs");
const makeWASocket = require("@whiskeysockets/baileys").default;
const { useMultiFileAuthState, DisconnectReason } = require("@whiskeysockets/baileys");
const pino = require("pino");
const qrcodeTerminal = require("qrcode-terminal");
const QRCode = require("qrcode");

const AUTH_DIR = path.join(__dirname, "auth");
const QR_PNG = path.join(__dirname, "login-qr.png");

function cleanupQr() {
  try { fs.unlinkSync(QR_PNG); } catch (_) {}
}

async function main() {
  const { state, saveCreds } = await useMultiFileAuthState(AUTH_DIR);
  let qrShown = false;

  function connect() {
    const sock = makeWASocket({
      auth: state,
      logger: pino({ level: "silent" }),
      browser: ["WhatsApp Daily Messages", "Chrome", "1.0.0"],
    });

    sock.ev.on("creds.update", saveCreds);

    sock.ev.on("connection.update", async (update) => {
      const { connection, qr, lastDisconnect } = update;

      if (qr && !qrShown) {
        qrShown = true;
        console.log("\n==============================================");
        console.log(" Scan this QR with WhatsApp on your phone:");
        console.log(" WhatsApp > Settings > Linked Devices > Link a Device");
        console.log("==============================================\n");
        qrcodeTerminal.generate(qr, { small: true });
        try {
          await QRCode.toFile(QR_PNG, qr, { width: 400, margin: 2 });
          console.log("\n(A scannable image was also saved to: " + QR_PNG + ")\n");
        } catch (_) {}
      }

      if (connection === "open") {
        // Reaching "open" means we authenticated successfully. (For QR logins
        // the creds.registered flag stays false — it's only set by the
        // pairing-code flow — so do NOT gate success on it, or this process
        // would hang forever and hold the connection, blocking later sends.)
        console.log("\n\u2705 Linked successfully! Session saved. You can close this.\n");
        cleanupQr();
        setTimeout(() => process.exit(0), 2500);
      }

      if (connection === "close") {
        const code = lastDisconnect && lastDisconnect.error && lastDisconnect.error.output
          ? lastDisconnect.error.output.statusCode
          : undefined;
        if (code === DisconnectReason.loggedOut) {
          console.error("\nLogged out / pairing rejected. Try again.\n");
          process.exit(1);
        }
        // restartRequired (515) after first scan, or any transient close:
        // reconnect using the saved state to finish registering.
        connect();
      }
    });
  }

  connect();
}

main().catch((err) => {
  console.error("Login failed:", err && err.message ? err.message : err);
  process.exit(1);
});
