# 2026-11-24 · Worlds Upon The Wind: a solo dev's launch postmortem and open-source project

[中文](README.md) | **English**

![Worlds Upon The Wind gameplay](https://raw.githubusercontent.com/max99x/wutw-public/ea0fb2396e040fd39ff54558b8073417e196df60/screenshot.png)

*Gameplay, from the author's repository (CC0).*

## What it is

Max Shawabkeh spent 18 solo months in Godot 4.7 on the deckbuilder *Worlds Upon The Wind*, released it on Steam on 2026-07-23 at $10, and four months later posted a full sales postmortem on Reddit, with a Steamworks screenshot behind every figure. In September he released the whole game as CC0. It is a rare launch record with the original receipts attached, plus a shipped commercial Godot project.

## Original source

- Original post: [Worlds Upon The Wind: Deckbuilder Post Mortem and Sales Report](https://www.reddit.com/r/IndieDev/comments/1y3yap1/worlds_upon_the_wind_deckbuilder_post_mortem_and/) (Reddit r/IndieDev, 2026-11-23)
- Repository: [max99x/wutw-public](https://github.com/max99x/wutw-public) (CC0-1.0, a read-only mirror that follows the Steam release; audio excluded)
- Steam page: [Worlds Upon The Wind](https://store.steampowered.com/app/3640430/Worlds_Upon_The_Wind/)
- Author's material: the six Steamworks screenshots in the post (units, wishlists, daily units, demo, playtime) and his comment-reply on wishlist conversion
- Calendar rules: [Steam Personal Calendar](https://partner.steamgames.com/doc/marketing/visibility/personalcalendar), [Release Dates](https://partner.steamgames.com/doc/store/release_dates)

## The books (the author's numbers)

| Item | Value |
|---|---|
| Effort | about 60 h a week for 18 months |
| Units in four months | 5,977 |
| Gross / net revenue | $54,894 / $47,875 |
| Returns | 163 (2.8%) |
| Positive reviews | 98% |
| Marketing spend | about $15k; roughly $5 an hour by his reckoning |

| Channel | Spend | Result |
|---|---|---|
| Reddit ads (2026-04 to 08) | a little over $10k | about 8k wishlists by release, 7k of them from the ads; about $1.10 each in the US |
| Marketing agency | about $2.5k | pretty much no impact |
| Creator sponsorships | about $3k | a couple hundred sales, not breaking even |
| About 10 Steam events | not stated | close to zero |
| Summer Next Fest | free | about 450 wishlists |
| Switching to an exact release date | free | listed on Steam's release calendar, about 300 extra wishlists a day |

## How it works

My reading, not the author's words:

- **The release date is the cheapest visibility slot.** The store page said "Q3 2026" until a week before launch. The moment it showed an exact date the game entered Steam's calendar. The documentation asks for a visible Coming Soon page with a specific date: three weeks ahead for the front page, 60 days for the dedicated calendar page, and a delay of more than 24 hours inside the last two weeks removes the game.
- **Paid wishlists convert poorly.** In the comments the author adds an overall conversion of 11.3% against a Steam average of 15%, with the launch-month cohort converting 10x higher than the earlier ones. The people who paid were mostly those who reached the store page during launch week.
- **The ad spend did not come back directly (an estimate).** Reading the author's charts, wishlists produced about 2,600 purchases in total. The 7k paid wishlists map to at most about 790 units, about $4,400 to the developer, against a little over $10k spent; with the conversion gap above, closer to a hundred units. This is arithmetic on chart readings, not the author's conclusion, and any indirect effect on launch-week visibility cannot be seen in this data.
- **Gross is not take-home.** Gross includes VAT and bundles, Steam takes about 30%, and after marketing about $18.5k remains for roughly 4,700 hours.

## What is in the open-source project

| Part | Content |
|---|---|
| Content data | one Resource (.tres) per card, relic, event and achievement, 3,003 in all; 860 scripts; 534 scenes; 93 shaders |
| Map generation | a C++ GDExtension: heightmaps → one distance field per biome → textures → sprite placement → one MultiMeshInstance2D pass; strict floating-point flags so a seed gives the same map everywhere |
| Global state | 13 autoload singletons; `utils/save_game.gd` is the single source of truth for saves and game state |
| Build | headless export scripts, a steamcmd upload script, and an addon that embeds the git commit |
| Art | public-domain ukiyo-e woodblock prints, with PSD sources in `art_src/` |

To open it: install Godot 4.7, clone the repository, import `wutw/project.godot` from the Project Manager, reopen once import finishes, press F5.

## Why it is worth a look

- **The books are real.** Most launch postmortems give results only. Here each channel's spend is set against the wishlists and sales it brought back, which is enough to rank priorities for a launch of your own.
- **The conclusions are directly usable.** Set an exact release date early. With a small budget, back one measurable channel. If an agency's pitch talks about astroturfing and bots, walk away.
- **A shipped Godot 4.7 reference project.** The README keeps a few honest notes, for example that quests are "probably the jankiest part of the codebase" and that the built-in background resource loader is "extremely buggy as of 4.7", which is why a preloader exists.
- **Limits, read from the author's material and not from running it:** one $10 2D deckbuilder, English only, advertised in the US, so the numbers do not transfer to other games or regions; the repository is about 3.2 GB, has no audio, and its Wwise code does nothing at runtime; the Japanese dictionaries and fonts carry CC-BY-SA and OFL licences, not CC0; the build scripts contain hard-coded Windows paths.
- **Two figures that do not line up:** the post says about 8k wishlists at release while the chart reads about 6k before the launch jump; the post says 20% more players tried the demo while the screenshots show 7,105 and 5,090 unique users.
