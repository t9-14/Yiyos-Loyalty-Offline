# Yiyo’s Loyalty Card

A phone-only loyalty prototype for a single café counter, separate from the cash register. The offline cashier pilot issues individual QR cards and saves pretend paid stamps in browser storage.

## Run it in VS Code

Clone this repo and open the project folder in VS Code. From its terminal on Windows with Python installed:

```powershell
py -m http.server 4173 --directory dist
```

Open http://localhost:4173 and choose **Try the offline cashier pilot**. On macOS or Linux use `python3` instead of `py`. Use HTTPS on a phone; opening the HTML as a file cannot enable the service worker or camera. No package installation is required to run the prototype.

## Airplane-mode test

1. Open the offline pilot while online on one cashier phone. Wait for **Offline files ready**, then save the page to the home screen.
2. Fully close it, turn on airplane mode with Wi-Fi off, and reopen it. Tap **New test card**.
3. Photograph the QR with a second phone, then scan that photo from **Scan a card** on the cashier phone. Scanning alone does not add a stamp. If camera permission fails, enter the card code manually.
4. Enter pretend paid order **101**, add the stamp, then close and reopen the app while still offline.
5. Find the same card and confirm it has one stamp. Reusing order 101 should not change the balance.

## Scope and verification

Test data only. Records stay in the cashier phone’s browser. There is no sync, backup, account recovery, staff authentication, connection to the POS, or real reward fulfillment. Clearing browser site data erases test records. Do not use it for real transactions. The cold-launch and camera steps still need verification on the actual cashier phone.

Run `node tests/offline.test.cjs` to check distinct card IDs, lookup without stamping, duplicate order refusal, storage failure, and reopening saved records.

- `dist/index.html`: original camera demo.
- `dist/offline.html`, `offline-ui.js`, and `offline-ledger.js`: offline pilot and local data.
- `dist/loyalty-sw.js` and `loyalty.webmanifest`: offline files and install settings.
- QR dependencies: jsQR and QR Code Generator. Their license notices are included in `dist/`.
