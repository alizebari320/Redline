## 3.0.1 — Alpha Go

Installs over 3.0.0 and keeps your progress.

- **Handling:** every car is set up for the body it has, from driven wheels to height and gears. With the driving aids off, cars let go gradually and can be caught.
- **Touch screen:** the speedometer and messages no longer cover your car.
- **Smoothness:** the race overlay is redrawn a few times a second instead of thirty, and opening the map takes no long step.
- **Other drivers:** rivals avoid stopped cars and make human mistakes; traffic drives round you and crashes less.
- **Cockpits:** all 18 checked in rain, in a tunnel and on hills.
- **Badini:** 166 texts and three signs corrected in a second reading.

### New since 2.3.0

The game has a new name and the A7 logo. It was called REDLINE: Midnight Rush before.

- **Cars:** 15 new cars by the artist Daniel Zhabotinsky, each with its own cabin, replace every car that was drawn by code. With the BMW M4, BMW M3 E30 and Tesla Model 3 there are 18.
- **Linux:** the [packages](https://github.com/alizebari320/alpha-go/tree/downloads/3.0.0) hold the same game. File names keep the word `redline`, so an installed version updates and keeps its saves.
- **Cockpits:** you sit in the car's own interior and see the road through the windscreen. The BMW and Tesla cabins were cut again from their models, with pillars, doors, roof and mirrors in place. Seat height can be changed.
- **Smoothness:** saving no longer blocks a drive, shop signs are not rebuilt as you pass, and touch reaches the car in the same step.
- **Badinan Coast:** a new loop with the shopping avenue of Nizarke, the garden quarter of Malta and the road over Mount Gara, and a race along it.
- **Performance test** under Settings > Display: a minute and a half, with a report you can send.

### Android: read this before installing

**Preview.** [Download alpha-go-3.0.0-android-arm64.apk](https://raw.githubusercontent.com/alizebari320/alpha-go/a660a50d0aca0a848a310169405c9e039448e084/alpha-go-3.0.0-android-arm64.apk) (55.6 MB).

For Android 7 or later on a 64-bit ARM phone or tablet.

**If you have 3.0.0,** open the new file and install it over the old app. Do not remove 3.0.0 first.

**If you have 2.3.0 or an older version:** since 3.0.0 the game is signed with a **new key**, and Android refuses to install it over those. To use it on the same phone you have to remove the old app first, and **that deletes its progress for good**. The game cannot export progress. Keep the old app if you want to keep that progress.

The certificate is named in `scripts/release-certificate.json`. Put `SHA256SUMS` beside the download and run `sha256sum --ignore-missing -c SHA256SUMS` to check the file.

### Known limits

- Speed on real phones has not been measured. Please run the performance test and send the report.
- A native speaker has not reviewed the Badini texts yet.
- Online play needs 3.0.1 on every device and server.
- The fifteen new cars come from one artist and share one style.

Cars: Daniel Zhabotinsky, SRT Performance, Martin Trafas and Ameer Studio, all [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), adapted for this game. [All credits](https://github.com/alizebari320/alpha-go/blob/main/ASSET_CREDITS.md) · [Fleet table](https://github.com/alizebari320/alpha-go/blob/main/docs/fleet.md)
