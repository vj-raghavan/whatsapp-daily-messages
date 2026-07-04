# WhatsApp Daily Messages 💬

Automatically sends a warm WhatsApp message to one person (e.g. your mum)
**every morning and every night, 7 days a week**, from your Mac.

It sends over the network as a **linked device** (like WhatsApp Web) — no
third‑party service, no API keys, and it works even while the Mac is **locked
with the display asleep**. The send time is randomly varied within a window
each day, so it feels like a natural habit rather than a robot.

> **You do not need to be a programmer to set this up.** Follow the steps below
> in order. The only things you must do are: set a phone number, pair with your
> WhatsApp once (scan a QR), and run two commands.

---

## What you'll need first (Prerequisites)

1. **A Mac that stays powered on.** It can be locked with the screen asleep —
   it just must not be shut down. (An always‑on Mac mini is perfect.)
2. **Node.js** installed (e.g. via [Homebrew](https://brew.sh): `brew install node`).
3. **Your phone with WhatsApp**, for a one‑time QR scan to pair.
4. **The recipient's phone number** in full international format (with country code).

---

## Step 1 — Set the phone number (required)

Open the file **`config.sh`** in any text editor (TextEdit is fine) and change
this line:

```sh
RECIPIENT_PHONE="+15551234567"   # <-- CHANGE THIS to your mum's number
```

Put the real number inside the quotes. You can type it naturally — the tool
automatically removes spaces, dashes, and the `+`:

```sh
RECIPIENT_PHONE="+91 88259 96299"
```

**Rules:**
- Always include the **country code** (e.g. `91` India, `61` Australia,
  `1` USA/Canada, `44` UK).
- Do **not** include the leading `0` of a local number — the country code
  replaces it.

> 🔒 **Safety:** until you replace the placeholder number, the tool runs in
> "dry run" mode and **sends nothing** — so you can test the setup safely.

---

## Step 2 — Pair with your WhatsApp (one time)

The sender connects to WhatsApp as a **linked device** on your account, exactly
like WhatsApp Web. Pair it once:

```bash
cd "/Users/vijayaraghavanraman/Code/whatsapp-daily-messages/node-sender"
npm install
npm run login
```

A QR code appears in the terminal (and is saved as `login-qr.png`). On your
phone: **WhatsApp → Settings → Linked Devices → Link a Device**, then scan it.
When it says "Linked successfully", you're done — the session is saved in
`node-sender/auth/` and reused automatically from then on.

> ⚠️ Your phone must come online at least once every **~14 days**, or WhatsApp
> unlinks the device. If sends start failing with "logged out", just run
> `npm run login` again.

> 🔐 The `node-sender/auth/` folder gives access to your WhatsApp account.
> Never share it or commit it anywhere (it's already in `.gitignore`).

---

## Step 3 — Do a test send (recommended)

```bash
cd "/Users/vijayaraghavanraman/Code/whatsapp-daily-messages"
./test_send.sh morning
```

This sends a real message **immediately** (no waiting). Check the chat in
WhatsApp to confirm it arrived. Try the night message too:

```bash
./test_send.sh night
```

---

## Step 4 — Turn on the daily schedule

Once a test send works, install the two daily schedules (morning + night):

```bash
./install.sh
```

That's it — a message goes out every morning and every night, at a slightly
different (natural) time within each window.

To confirm the schedules are installed:

```bash
launchctl list | grep whatsapp
```

You should see two lines ending in `whatsapp.morning` and `whatsapp.night`.

---

## How it works (in plain English)

- Two scheduled jobs (Apple's built‑in **`launchd`**) wake up every day: one at
  the **start of the morning window** (default **08:00**) and one at the
  **start of the night window** (default **21:00**).
- When a job wakes up, it doesn't send immediately. It first waits a **random**
  amount of time inside the window (e.g. somewhere between 08:00 and 09:30 in
  the morning). This makes each day's send time feel natural and different.
- It then picks a **random message** from the matching list, making sure it's
  **not the same one as last time**, and sends it over the network as a
  **linked device** on your WhatsApp account (`node-sender/send.js`).
- Because sending is network‑based, it works with the Mac **locked** and the
  **display asleep** — no apps open on screen, no simulated keystrokes.
- Everything that happens is written to **`logs/sent.log`**.

---

## Viewing the logs

To see a history of what was sent and when:

```bash
cd "/Users/vijayaraghavanraman/Code/whatsapp-daily-messages"
cat logs/sent.log
```

Other log files in `logs/` (`morning.out.log`, `night.out.log`, etc.) capture
raw output from the scheduled jobs — useful if something goes wrong.

---

## Changing times and messages

### Change the time windows
Edit `config.sh` and adjust these (24‑hour `HH:MM` format, Mac's local time):

```sh
MORNING_WINDOW_START="08:00"
MORNING_WINDOW_END="09:30"
NIGHT_WINDOW_START="21:00"
NIGHT_WINDOW_END="22:00"
```

After changing the **start** times, re‑run `./install.sh` so the schedule
updates (it's safe to run again).

> If the recipient is in another timezone, remember the windows are in **your
> Mac's** timezone — convert accordingly.

### Change the messages
Edit **`morning_messages.txt`** and **`night_messages.txt`**. Put **one message
per line**. Add, remove, or reword as many as you like — emoji are welcome. No
need to reinstall; the new messages are used on the next send.

---

## Keeping the Mac ready at send time

The Mac can be locked with the display asleep, but it must not be in **full
system sleep** at send time (`launchd` will run a missed job after the next
wake, but the send would be late). On an always‑on Mac mini this usually isn't
a problem.

To be extra safe you can prevent full system sleep while on power:

```bash
sudo pmset -c sleep 0
```

---

## Uninstalling

To stop the daily messages:

```bash
cd "/Users/vijayaraghavanraman/Code/whatsapp-daily-messages"
./uninstall.sh
```

This removes the schedules only. Your config, messages, logs, and the WhatsApp
pairing are kept, and you can re‑enable everything any time with `./install.sh`.

To also unlink the sender from your WhatsApp account: on your phone go to
**WhatsApp → Settings → Linked Devices** and remove "WhatsApp Daily Messages",
then delete the `node-sender/auth/` folder.

---

## Troubleshooting

| Problem | Likely fix |
| --- | --- |
| Log says "not logged in" or "logged out". | Re‑pair: `cd node-sender && npm run login` (phone may have been offline > 14 days). |
| Log says "could not connect/send after N attempts". | Check the Mac's internet connection. Also make sure no stray `node login.js` process is running (it holds the WhatsApp connection): `pkill -f "node login.js"`. |
| "DRY RUN" appears in the log and nothing sends. | You haven't replaced the placeholder number in `config.sh` yet (Step 1). |
| Log says the number "is not registered on WhatsApp". | Check the number in `config.sh` includes the **country code** and **no leading 0**. |
| Log says "node executable not found". | Install Node.js (`brew install node`), or update the path list in `send.sh`. |
| Schedules don't appear in `launchctl list`. | Re‑run `./install.sh`; make sure you ran it from inside the project folder. |
| Want to test without waiting. | Use `./test_send.sh morning` (or `night`) — it sends instantly. |

To check what the scheduler thinks is going on:

```bash
launchctl list | grep whatsapp
cat logs/sent.log
cat logs/morning.err.log
cat logs/night.err.log
```

---

## What's in this folder

| File | What it's for |
| --- | --- |
| `config.sh` | **Your settings** — phone number and time windows. |
| `morning_messages.txt` | The pool of morning messages (one per line). |
| `night_messages.txt` | The pool of night messages (one per line). |
| `send.sh` | The main script: picks a message and triggers the send. |
| `node-sender/` | The headless WhatsApp sender (linked device). `login.js` pairs once; `send.js` sends. |
| `node-sender/auth/` | Your saved WhatsApp session — **secret**, never share. |
| `test_send.sh` | Sends a message **right now** for testing. |
| `install.sh` | Turns on the daily morning + night schedules. |
| `uninstall.sh` | Turns the schedules off. |
| `launchagents/` | Templates used to build the schedule files. |
| `logs/` | Logs of what was sent (created automatically). |
| `.state/` | Remembers the last message used (created automatically). |

---

Made with ❤️ to help you stay in touch.
