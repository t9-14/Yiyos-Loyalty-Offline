# Yiyo’s Loyalty Card Offline — connected Android cashier

The current cashier application is v1.0. The owner operates a single Android device that creates and scans customer QR codes, records one stamp per unique paid order, redeems one eligible drink per ten stamps, exports/restores private backups and keeps working without internet. The customer may carry a photo of the same QR or view the synchronized online card. No POS integration or personal customer information is required.

**Current editable Android source:** [Yiyos-Loyalty-Cashier-Source-v1.0.zip](Yiyos-Loyalty-Cashier-Source-v1.0.zip). Extract and open the cashier folder in VS Code. The Java wrapper, bundled web UI, QR libraries, build instructions and tests are included. The [separate database schema](loyalty-schema.sql) is included in the archive and used in the dedicated loyalty project. Never run it in a different project without reviewing it.

Customer app: https://t9-14.github.io/Yiyos-Loyalty-Online/
Customer repository: https://github.com/t9-14/Yiyos-Loyalty-Online

The hosted database and website flow are verified against disposable data. The actual cashier phone's camera, offline reopening, online reconnect, file-picker backup/restore and staff setup must be checked before live customer enrollment. The older browser pilot files in this repository remain for historical reference; they do not sync with this Android app. Use the v1.0 Android source, not the historical test pages.

Staff credentials, signing keys, production backups and customer card links are intentionally excluded from this public repository. The actual APK and cashier configuration are supplied privately to the store owner. This project does not support simultaneous cashier devices. The customer's online balance is the last synchronized state; the physical cashier is authoritative for redemptions.
