# Badini text: for review by a native speaker

**No native speaker has read this translation yet.** It was written with care from
grammar and vocabulary of the Duhok and Zakho area, but by a machine, and some choices
below are guesses. Every one of them can be changed without knowing how to program:
in a spreadsheet, or directly in `core/badini_text.gd`.

## Reviewing in a spreadsheet

1. `python3 scripts/badini-sheet.py export badini.csv` writes all texts into one table. Open
   it in Google Sheets (File → Import), Excel or LibreOffice. The texts that players see
   most come first: menus, driving buttons, instruments and settings. Stories and names of
   places come last.
2. Read **English** and **Badini**. Where the Badini is wrong, write the whole better text
   into **Correction**. Leave it empty where the text is good. Nothing else needs filling
   in; changes in the other columns are not used.
   - **Uncertain** is *yes* for the texts that are listed on this page; start with those.
     **Note** says what is uncertain and names other words.
   - Keep the signs `#`, `{0}`, `{=0}`, `{nitro}` and `@`: the game puts figures, names and
     buttons there. If the figures change places, number them: `#2 … #1`.
   - Keep the text about as short as it was; it has to fit a button on a phone.
   - A space before `+`, `-` or `@` at the start of a cell only stops the spreadsheet from
     taking it for a formula.
3. Save or download it as CSV and run `python3 scripts/badini-sheet.py import badini.csv`. It
   puts the corrections into the game's file and lists what it did not take, and why.
   Letters of other keyboards (ي ك ھ ٣) become the ones used here.
4. Run `bash tests/run.sh badini` to see whether everything still fits.

Signs on buildings are not in the sheet; they are in `world/signs.gd`.

## Decide these first

Each of these is used in many places, so one answer corrects many texts.

| | Question | Now | Other |
|---|---|---|---|
| 1 | "Drive": the button of the main menu and every "drive …" | لێ بخوڕە (لێخوڕین) | بهاژۆ (هاژۆتن), which a sign already says: هێدی هاژۆ |
| 2 | "Event", which is also taxi work, parking and escaping from the police | پێشبڕک | ڕوودان، چالاکی |
| 3 | "Career" in the main menu | کارنامە | پیشە |
| 4 | "Win / beat": is ببە, from برن, understood, or read as "become"? | ژ سێبەرا خۆ ببە | ب سەر سێبەرا خۆ بکەڤە |
| 5 | "New" and "again" | نوی، ژ نوی | نوو، ژ نوو |
| 6 | Gender of key and gear | کلیلا ئێکێ (feminine), گێڕی بگوهۆڕە (masculine) | کلیلێ ئێکێ، گێڕێ بگوهۆڕە |
| 7 | "Car": the menus and the signs differ | ترۆمبێل in menus, ترومبێل on four signs | one of them everywhere |
| 8 | "Replay" | دووبارەدیتن | ڤەدیتن، ریپلەی |
| 9 | "Roundabout" in spoken directions | بازنە | فلکە |
| 10 | "Circuit" races on streets and tracks | پێشبڕکا گۆڕەپانێ | پێشبڕکا خولان |

## Correcting or adding text in the file

`core/badini_text.gd` has one line for each text: the English on the left, the Badini on
the right. The top of the file explains the signs `#`, `{0}`, `{=0}` and `@`.
After a change run `bash tests/run.sh badini`. It fails with a list of

- texts in the scripts or on the screen that are still English (`UNTRANSLATED file:line`),
- letters that are missing in the fonts,
- texts that no longer fit, or lie on top of each other, on a phone or a desktop.

New English text anywhere in the game appears in that list by itself, ready to paste.
Text that is built from pieces may need an example in `PARTS`, and text that no player
sees a place in `UNSEEN`; both are in `tests/badini_audit.gd`.

## General choices

| Topic | Chosen | Alternative | Why |
|---|---|---|---|
| Digits | 0 1 2 3 | ٠ ١ ٢ ٣ | Speed, times and scores change all the time and stand beside Latin units (km/h). One kind of digit everywhere is easier to read. Both are used in Duhok. |
| Units | کم، م، ملم، چرکە، خولەک، کگم، بار; but km/h, hp, kW, XP | کم/دەمژمێر، هێزا هەسپی | Speedometers of real cars show km/h. |
| Letter for dark l | always ل | ڵ | ڵ belongs to Sorani. The first version had both. |
| Long vowel "û" | وو (سنوور) | و | Common in Badini print in Arabic script. |
| Form of address | تو, singular | هوین | The game speaks to one driver. |
| Commands | بگوهۆڕە، هەلبژێرە | گوهۆڕین، هەلبژارتن | Buttons are commands to the game. Where English has a noun the noun is used. |
| Case in built text | the inserted name keeps its plain form: `بزڤڕە چەپێ بۆ ڕێکا بەندەرگەهێ` | the oblique ending for each name | A name can be put into many sentences. Please say where it sounds wrong. |
| Gender | ترۆمبێل, ڕێک, یاری, کلیل, خال feminine; ماتۆڕ, گێڕ, تایەر, بازاڕ masculine | | گێڕ and تایەر are heard with both. |
| Verbs in two parts | لێ بخوڕە، لێ دخوڕی: ب and د stand between the parts | بلێخوڕە | As in لێ بدە. The noun is one word: لێخوڕین. |
| Sound "wî" | دویڤ، دویڤچوون، دویر، نوی | دووڤ، دوور، نوو | One form of the same sound everywhere. |
| Measuring | پیڤان، دپیڤیت، پیڤەر | پێڤان، پێڤەر | The file had both. |
| Letter h | ه | ھ | They look the same inside a word. Signs and names on the map still use ھ. |
| Player names, chat, rooms, plates | never translated | | They belong to the players. |

## Glossary

| English | Badini | | English | Badini |
|---|---|---|---|---|
| car | ترۆمبێل | | save | پاشەکەفت بکە |
| driver | شوفێر | | settings | ڕێکخستن |
| race, event | پێشبڕک | | delete | ژێ ببە |
| lap | خول | | change | بگوهۆڕە |
| round (of a cup) | گەڕ | | choose | هەلبژێرە |
| gate | دەرگەهـ | | back | ڤەگەڕە |
| points | خال | | level | ئاست |
| rival | هەڤڕک | | reputation | ناڤ و دەنگ |
| road | ڕێک | | career | کارنامە |
| street, avenue | جاددە | | garage | گەراج |
| speed | لەز | | dealership | پێشانگەها ترۆمبێلان |
| time | دەم | | workshop | وەرشە |
| fuel | سۆتەمەنی | | tuning, set-up | ڕێکخستن |
| brake | بڕێک | | map | نەخشە |
| tire | تایەر | | destination | ئارمانج |
| wheel (rim) | چەرخ | | police | پۆلیس |
| gearbox, gear | گێڕ | | server | سێرڤەر |
| headlight | گلۆپ | | connection | گرێدان |
| ghost | سێبەر | | lobby | ژوور |
| damage | زیان | | replay | دووبارەدیتن |
| repair | چێکرن | | harbor | بەندەرگەهـ |
| now | نوکە | | district | تاخ |

## Uncertain choices

"Where" names the page or the section of `core/badini_text.gd`.

| English | Chosen | Alternative | Where, and what is uncertain |
|---|---|---|---|
| Career | کارنامە | پیشە، ژیانا پیشەیی | Main menu. کارنامە can also be understood as "program of work". |
| Event, events | پێشبڕک | ڕوودان، چالاکی | Also used for events that are not races, such as parking or taxi work. |
| Replay | دووبارەدیتن | ڤەدیتن، ریپلەی | A new word. |
| Lobby | ژوور | هۆلا چاڤەڕێبوونێ، لۆبی | Online. ژوور is "room" and also "inside". |
| Drive | لێ بخوڕە | بهاژۆ | Main menu. Both verbs are used in the texts. |
| Server | سێرڤەر | ڕاژە | The Kurdish word is known from news but rarely spoken. |
| Achievement | دەستکەفت | سەرکەفتن | |
| Challenge | تەحەدی | هەڤڕکی، بەربەرەکانی | تەحەدی is Arabic but usual in speech. |
| Fuel | سۆتەمەنی | بەنزین، پانزین | بەنزین is what people say; the game also has electric cars. |
| Brake | بڕێک | سترۆپ، فرێن | Loan words differ between Duhok, Zakho and the diaspora. |
| Gearbox, gear | گێڕ | گێربۆکس، گۆڕان | |
| Clutch | کلەچ | دەبریاج | دەبریاج is heard among older drivers. |
| Headlights | گلۆپ | لایت، چرا | |
| Horn | بۆری | هۆڕن | بۆری is also a pipe ("rally bar" uses it too). |
| Hood, bonnet | سەرپۆشا ماتۆڕی | بانێت، قەپاخ | |
| Bumper | دەعامی | پێشگر | From Arabic دعامية; usual at garages. |
| Dashboard instruments | نیشاندەر | عەداد | |
| Wipers | پاککەر | مەساحە | |
| Hazard lights | فلاشر (button), گلۆپێن مەترسیێ (list) | چوارگلۆپ | |
| Handbrake | بڕێکا دەستی | هاندبرێک | |
| Cornering, turn | زڤڕین | پێچ | پێچ is used only in one place name. |
| Roundabout | بازنە | فلکە، دەوار | فلکە is what signs in Duhok often say. Please decide. |
| Exit (of a road) | دەرکەفتن | دەرچوون | The same word is "finished, left" online. |
| Overpass, ramp | ڕێکا تەنشتێ | ڕامپ | For "slip road". |
| Roadworks | کارێ ڕێکێ | چاککرنا ڕێکێ | |
| Speed trap | خالا لەزێ, کامێرایێن لەزێ | رادار | رادار is often said for the police camera. |
| Pursuit | دویڤچوون | ڕاوەدوونان | |
| Busted | هاتییە گرتن | تو هاتیە گرتن | The verb form without تو may look unfinished. |
| Patrol, unit | دەوریە, پۆلیس | دوورییە، مەفرەزە | Police radio. |
| Suspect | گومانلێکری | تاوانبار | |
| Spike strip | بزمار | شریتا بزماران | |
| Taxi fare, trip | گەشت | کرێ | گەشت can suggest a holiday. |
| Parcel, cargo | بار | پۆستە، پاکێت | |
| Old Barto | مام بارتۆ | بارتۆیێ پیر | مام is warmer but adds respect that English does not have. |
| Mrs. | خاتوو | | |
| Ghost | سێبەر | تارمایی، خەیالەت | سێبەر is a shadow. |
| Win / Lose (rule) | برن / دۆڕان | سەرکەفتن / شکەستن | Short, because the label has little room. |
| Win, beat | ببە, ژ … ببە | ب سەر بکەڤە | From برن. Written the same as ببە "become"; the sentence has to tell them apart. |
| Won by you | تە بر | تو سەرکەفتی | |
| Gold, silver, bronze | زێڕ، زیڤ، برۆنز | زێڕین، زیڤین، برۆنزی | Nouns alone, adjectives with "medal". |
| Medal | میدالیا | مەدالیا | |
| Level | ئاست | لێڤل | |
| Loading | دهێتە ڤەکرن | دهێتە بارکرن | |
| Save | پاشەکەفت بکە | سەیڤ بکە، بپارێزە | |
| Keep this picture? / Keep | بهێلە | وەکی خۆ | |
| Cancel | پاشگەز بە | هەلوەشینە | |
| Confirm | پشتڕاست بکە | پەژراندن | |
| Reset X | ژ نوو ڕێکخستن: X | X ژ نوو ڕێک بخە | With a colon the name needs no ending. |
| Free (no money) | بێ بەرانبەر | خۆڕایی، بێ پارە | |
| Free (camera) | ئازاد | | |
| Finish (paint) | بریقە | جۆرێ بۆیاغێ | Matte is "without بریقە", so the heading may sound odd. |
| Pearl, satin | سەدەفی, نیڤ بریقەدار | پێرڵ، ساتین | |
| Vinyl | ستیکەر | ڤاینل | |
| Hue, saturation | ڕەنگ, تێریا ڕەنگی | | Colour mixer. |
| Spoiler, diffuser, splitter | سپۆیلەر، دیفیوزەر، سپلیتەر | | English words in Kurdish letters, as at a tuning shop. |
| Torque | هێزا زڤڕینێ | عەزم، تۆرک | |
| Suspension | هەلاویستن | سیستەمێ هەلاویستنێ، دۆبلێن، تەعلیق | The short form, because the label has little room. |
| Differential | دیفرێنشیەل | دەفرنسی | |
| Camber | لاریا تایەران | کامبەر | |
| V-Sync "Mailbox" | مەیلبۆکس | | A technical name. |
| Ambient occlusion | سێبەرا گۆشەیان | | |
| Anti-aliasing | نەرمکرنا کەڤیان | | |
| Night owls | شەڤنشین | شەڤڕەڤین | Cass on the radio. |
| The Watchmaker | دەمژمێرچێکەر | ساعەتچی | ساعەتچی is a real trade name. |
| Darling, dear | دەلالێ, دەلالێ من | گیانێ | |
| "Breakfast is on you" | تێشت ل سەر تەیە | تەعزیمە | |
| "Hm." / "Ha!" | هم. / ها! | | |
| Story jokes ("It is the exhaust", "I had lunch in it") | word for word | | Please check that they are still funny. |
| Essentials (settings tab) | گرنگترین | یێن پێدڤی، بنەڕەت | "The most important". پێدڤی is already the smallest choice for the instruments. |
| Hold or tap | گرتن یان دەستلێدان | پەستاندن یان لێدان | "Tap" is دەست لێ بدە everywhere; for a button people may say پێڤەنان. |
| Tap for nitro | نایترۆ ب دەستلێدانێ | | Without a verb, as a choice in a list. |
| Steering side | لایێ ستێرینگێ | ڕەخێ ستێرینگێ | ڕەخ may be more usual for "side". |
| Thumb | تلا مەزن | تبلا مەزن، بەرانک | Names of fingers differ from place to place. |
| Inside (camera button) | ژ ناڤدا | ناڤخۆ | Has to be one short word under a button. |
| SHIFT UP (on the dial) | گێڕ بلند | گێڕێ بلند بکە | The short form, so that it can be read at a glance. |
| LIMIT (on the dial) | سنوور | پڕ، زێدە | The engine is at its highest speed; سنوور is also a border between countries. |
| Smoothest (frames) | ژ هەمیان نەرمترە | ژ هەمیان ڕەوانترە | نەرم is "soft". |
| Canyon | گەلی | نهال | Redrock Canyon and the passes. |
| Heights, ridge | بلنداهی, چیا | | Names of districts. |
| Quay, pier | بەندەر, پێر | ڕەسیف، ئەسکەلە | بەندەر for the quay and بەندەرگەهـ for the harbor are close. |
| Promenade | پیاسەگەهـ | کۆرنیش | کۆرنیش is usual in Iraq. |
| Birch, cedar, aspen streets | تووس، ئەرز، سپیندار | | Trees. |
| Heron, tern | هێرۆن، تێرن | | No sure Badini names for these birds. |
| Car classes: muscle, hypercar | ماسڵ، هایپەرکار | | ڵ is used here for the English sound only. |
| Preset | ئامادەکری | پێشوەختە، وەکی ئاستێ گرافیکێ | Settings: "as the quality preset says". Workshop: a ready-made set-up. |
| In progress | یا بەردەوامە | د کاری دا | Achievements. |
| Playing | کار دکەت | دهێتە نیشادان | The replay is running. |
| Allowed | دەستویر هەیە | ڕێ پێدایە | Online: cars with upgrades. |
| More | پتر | زێدەتر | Driving button. |
| Rear-wheel drive, front-wheel drive, four-wheel drive | هێز ل سەر تایەرێن پاش | دەفعا پاش، دەبل | Literally "power on the rear tires". Mechanics may use another word. |
| Circuit race, Win circuit races | پێشبڕکا گۆڕەپانێ | پێشبڕکا خولان | گۆڕەپان is a field or square; the race runs on streets. |
| Mountain downhill, East descent, West descent | داکەفتن | داکەتن، هاتنا خوارێ | |
| Zawa Hill Climb | هلکەفتنا چیایێ زاوا | سەرکەفتنا چیایێ زاوا | سەرکەفتن is also "success". |
| The Late Show | بەرنامەیا دەرەنگان | درەنگ | Both spellings are seen in print. |
| Harbor Fuel, Sunset Fuel, Eastside Fuel, Ridge Fuel, Quay Fuel, Linden Fuel, Market Fuel, Airport Fuel, Sands Fuel, Bazaar Fuel, Shore Fuel | بەنزینخانا … | سۆتەمەنیا … | Stations. They also charge electric cars. |
| Accessibility | ئاسانکاری | ب ساناهیکرن | |
| No motion sensor on this device | هەستەوەرێ لڤینێ | سێنسەر | |
| High contrast | جوداهیا ڕەنگان | کۆنتراست | |
| Parcel delivery | گەهاندنا باری | گەهاندنا پۆستەیێ | The plural باران is also "rain". |
| Nothing personal | نە تشتەکێ کەسۆکییە | شەخسی | Achievement. |
| Watchmaker. Drives as if every corner were a gear he cut himself. | دشلیک | دشلی | The toothed wheel of a watch. |
| Four crates on ice, one hour of patience, compressed. | بەفر | جەمەد | بەفر is snow; is it also said for ice that is bought? |
| The whole department. No excuses. | هێجەت | بەهانە | |

Smaller doubts about single letters and words that appear in many texts:

- Number: the noun is ژمارە and the verb هژمارتن. Should the noun be هژمار?
- Smoke: دووکێل or دویکێل. Glass: شووشە or شویشە.
- Taxi: تەکسی in the texts, تاکسی on a sign.
- Tire: تایەر everywhere, لاستیک once (the compound in the workshop).
- Superlative: بلەزترین ڕێک or ڕێکا ژ هەمیان بلەزتر.

## The second reading

All 2,103 texts and all 127 signs, with the names on the map, were read once more, English beside
Badini. **This was again done by a machine. It was not a native review**, and nothing above
counts as confirmed by it. It changed 166 texts and three signs:

- **Wrong meaning.** "Type" in the credits (the fonts) said "write!". Rear-wheel drive was "support
  of the rear tires". A short buzz was "movement" instead of vibration. "In progress" and "excuses"
  were words that do not seem to exist.
- **Two words mixed up.** ڕێز (respect) for ڕیز (order); باران (rain) for loads.
- **Forms of Sorani.** بردن, پێشاندان, ڕێبوار, شت, یەکتر, جێگیر, پێوانەیی and چوار became برن,
  پێشدیتن, ڕێڤینگ, تشت, ئێکتر, جهگیر, پیڤانەیی and چار.
- **Grammar.** Key is feminine in every chapter of the story. Gear has its masculine ending. "Has" takes
  the oblique: ڤی ئامیری … نینە. The prefix stands inside two-part verbs: لێ بخوڕە.
- **One spelling for one word:** نوی, دویڤچوون, پیڤەر, دەرەنگ, مێهڤان, هاتییە, دەرئێخستن, داکەفتن, ل دەڤ,
  ڕاوەستە, دابخە, بجهـ بینە.
- **One translation for one term:** stations are بەنزینخانە and garages گەراج in the city and on the coast,
  paste is بلکینە on the button and in the sentence.
- **Signs:** جاددەیا بازاڕی (was بازاڕێ), کۆلانا گولان (had the Sorani ڵ), زارۆک دەرباز دبن (was one word).

## New in 3.0.0

Nobody has reviewed these yet either. Names of places are from the area around Duhok; please check spelling and the ending after جاددەیا, کۆلانا, تاخێ and ڕێکا. Signs are in `world/signs.gd`, all other texts in `core/badini_text.gd`. Changing a sign also needs the picture of all signs to be made again (see the top of `world/signs.gd`).

| English | Chosen | Alternative | Where, and what is uncertain |
|---|---|---|---|
| Nizarke; Nizarke Bazaar, Avenue, Road | نزارکێ; بازاڕێ / جاددەیا / ڕێکا نزارکێ | نزارکە | Signs, map. A place name near Duhok: is the base form right on a sign that stands alone? |
| Malta; Malta quarter, Malta Street | مالتا; تاخێ مالتا, جاددەیا مالتا | | A quarter of Duhok, not the island. Is an ending needed? |
| Mount Gara; Gara road, Gara viewpoint | چیایێ گارەی; ڕێکا چیایێ گارەی, دیمەنگەها گارەی | گارا | Both forms of the name are seen in print. |
| Olive Lane | کۆلانا زەیتوونێ | زەیتوینێ | Spelling of the vowel. |
| Sea Lane | کۆلانا دەریایێ | | |
| Pomegranate Lane | کۆلانا هنارێ | | |
| Narcissus Lane | کۆلانا نێرگزێ | | |
| Chamomile Lane | کۆلانا بەیبوونێ | بەیبینێ | The word for chamomile differs from place to place. |
| Spring Lane | کۆلانا کانیێ | | A spring of water, not the season. |
| The headland | سەرێ دەریایێ | | Map. Literally "head of the sea". |
| Gara Run (race) | لەزا چیایێ گارەی | پێشبڕکا گارەی | "The speed of Mount Gara" may sound odd for a race. |
| Through Nizarke and Malta, then over Mount Gara. | د ناڤ نزارکێ و مالتا ڕا، پاشی ب سەر چیایێ گارەی دا. | | Text of that race: the pairs د ناڤ … ڕا and ب سەر … دا. |
| Performance test | تاقیکرنا کارکرنێ | تاقیکرنا لەزا یاریێ | Settings. کارکرن is "working"; the test measures how smooth the game is. |
| Drives a fixed route … until you share it | بۆ خولەکەک و نیڤێ … هەتا تو بەلاڤ بکەی | | دهاژۆت has no subject, and بەلاڤ کرن can also mean "publish". |
| The report was copied. Paste it into a message; Paste | ڕاپۆرت هاتە کۆپیکرن. د نامەیەکێ دا بلکینە. | پێڤە بکە، دانێ | "Paste" as بلکینە ("stick on"). |
| Seat height; Highest | بلنداهیا کورسیکێ; هەرە بلند | | |
| How high the driver sits in the cockpit view | شوفێر د دیمەنێ ناڤ ترۆمبێلێ دا چەند بلند بڕوینیتە خوارێ | دڕوینیت | The sentence says "high" and "down" together. |
| Alpha Radio; Alpha Go tag | ڕادیۆ ئەلفا; نیشانا Alpha Go | | The name of the game stays in Latin letters. |

## Left in Latin letters on purpose

- Names of cars, their makers and songs; Alpha Go in the logo.
- km/h, mph, hp, kW, XP, GPS, FPS, MSAA, FXAA, SMAA, ABS, TC, Forward+.
- Keys and gamepad buttons, as they are printed on them: ENTER, ESC, LB, START.
- Godot, Barlow, the licences and their authors; file names and network addresses.
- The word "English" in the language setting, so that it can be found again.
- Signs on buildings, cars and plates of the city. The coast has its own signs in Badini
  in both languages.

Radio stations and people are written in Badini letters (نیۆن تاید، نۆڤا ئۆکافۆر).

## Layout

Badini menus are mirrored: rows, tabs, numbers and arrows begin on the right, and the left
arrow key goes forward. The list of the photo
studio is mirrored too. The map, the button editor, the replay bar and the
instruments keep their places, because they show real directions or are learned by hand;
only their text runs from right to left.
