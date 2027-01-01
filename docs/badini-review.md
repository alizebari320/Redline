# Badini text: for review by a native speaker

**No native speaker has read this translation yet.** It was written with care from
grammar and vocabulary of the Duhok and Zakho area, but by a machine, and some choices
below are guesses. Every one of them can be changed in `core/badini_text.gd` without
knowing how to program.

## How to correct or add text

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
| Long vowel "û" | وو (دووڤچوون) | و | Common in Badini print in Arabic script. |
| Form of address | تو, singular | هوین | The game speaks to one driver. |
| Commands | بگوهۆڕە، هەلبژێرە | گوهۆڕین، هەلبژارتن | Buttons are commands to the game. Where English has a noun the noun is used. |
| Case in built text | the inserted name keeps its plain form: `بزڤڕە چەپێ بۆ ڕێکا بەندەرگەهێ` | the oblique ending for each name | A name can be put into many sentences. Please say where it sounds wrong. |
| Gender | ترۆمبێل, ڕێک, یاری feminine; ماتۆڕ, گێڕ, تایەر masculine | | گێڕ and تایەر are heard with both. |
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
| Event | پێشبڕک | ڕوودان، چالاکی | Also used for events that are not races, such as parking or taxi work. |
| Replay | دووبارەدیتن | ڤەدیتن، ریپلەی | A new word. |
| Lobby | ژوور | هۆلا چاڤەڕێبوونێ، لۆبی | Online. ژوور is "room" and also "inside". |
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
| Pursuit | دووڤچوون | ڕاوەدوونان | |
| Busted | هاتیە گرتن | تو هاتیە گرتن | The verb form without تو may look unfinished. |
| Patrol, unit | دەوریە, پۆلیس | دوورییە، مەفرەزە | Police radio. |
| Suspect | گومانلێکری | تاوانبار | |
| Spike strip | بزمار | شریتا بزماران | |
| Taxi fare, trip | گەشت | کرێ | گەشت can suggest a holiday. |
| Parcel, cargo | بار | پۆستە، پاکێت | |
| Old Barto | مام بارتۆ | بارتۆیێ پیر | مام is warmer but adds respect that English does not have. |
| Mrs. | خاتوو | | |
| Ghost | سێبەر | تارمایی، خەیالەت | سێبەر is a shadow. |
| Win / Lose (rule) | بردن / دۆڕان | سەرکەفتن / شکەستن | Short, because the label has little room. |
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
| From the avenue of Nizarke … to the dam road | ژ جاددەیا نزارکێ د ناڤ باغچێن مالتا ڕا، و پاشی ب سەر چیایێ گارەی دا هەتا ڕێکا سکری | | Text of that race: the pairs د ناڤ … ڕا and ب سەر … دا. |
| Performance test | تاقیکرنا کارکرنێ | تاقیکرنا لەزا یاریێ | Settings. کارکرن is "working"; the test measures how smooth the game is. |
| Drives a fixed route … until you share it | بۆ خولەکەک و نیڤێ … هەتا تو بەلاڤ بکەی | | دهاژۆت has no subject, and بەلاڤ کرن can also mean "publish". |
| The report was copied. Paste it into a message. | ڕاپۆرت هاتە کۆپیکرن. د نامەیەکێ دا بلکینە. | پێڤە بکە | "Paste" as بلکینە ("stick on"). |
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
