# GoldPilot Forever
English · [Español](README.md)

Economy addon for **World of Warcraft: Forever**. It shows vendor prices and auction prices in the tooltips, values the bag and bank inventory per character or for the whole account, and buys at the auction house whatever is below vendor price to sell it to the merchant. Auction prices come from what the player observes when opening the auction house and, only if they use it, from the [optional app](#optional-app); prices are not read from other addons. All queries go through a single auction house access and let other addons' scans through.

The `/gpilot` window has seven side tabs, on the right like the character sheet's: Now, Inventory, Trading, Profits, Zones, Craft and Settings. In the auction house it adds the GoldPilot, GP Compras and GP Ganancias tabs.

Commands: `/gpilot` opens or closes the window, `/gpilot help` shows the help and `/gpilot version`, the version. `/gpilot scan` starts the full scan, `/gpilot lista` opens the shopping list and `/gpilot ganancias`, the business report. The full list of commands is in [docs/USO.md](docs/USO.md).

## Documentation

- [Usage](docs/USO.md): tooltips, auction house, buying, shopping list, profits, window and settings.
- [Product proposal](docs/PROPUESTA.md): vision, viable and discarded features, interface, roadmap, risks and open decisions.
- [Architecture](docs/ARQUITECTURA.md): modules, data classes, storage, communication with the optional app and tests.
- [Technical decisions](docs/DECISIONES.md).
- [Research: API, auction house and data sources](docs/investigacion/01-api-y-mercado.md).
- [CHANGELOG](CHANGELOG.md) · [TODO](TODO.md)

## Requirements

- WoW Forever client (Interface 16001, reference build 1.60.1.70862).
- No dependencies. Optional: TomTom, already used to mark the next stop on the route, and the [optional app](#optional-app).

## Optional app

[GoldPilot Companion](companion/README.md) queries the auction house with the Blizzard API from the player's PC, with their own credentials, and generates the `GoldPilot_Market` data addon. GoldPilot uses the prices from the optional app, identifies their source as the Blizzard API and stops using them after 30 days; see the [privacy policy](docs/PRIVACIDAD.md). The «Update prices» button in Settings reloads the interface to load the new data. Its age is shown next to the button; [companion/README.md](companion/README.md) explains how to start and stop it manually. `/gpilot diag` reports its status and the «Use prices from the desktop app» setting lets you ignore them. It is not distributed packaged yet: it runs with Python from the source code. Without it, GoldPilot works just the same.

## Installation

- Install it from CurseForge when it is available, or copy the `GoldPilot` folder into `World of Warcraft\_forever_\Interface\AddOns` and restart the game.
- Check that the addon is enabled on the character selection screen.

## Usage

- Hover over a supported item to see its vendor price and, if it has been observed, its auction price, age and recommendation. Hold **Shift** to see more detail.
- Opening the auction house runs a full scan (30-40 s; the server allows one every 15 minutes) and, with a GoldPilot tab in view, watches the auction house between scans. A thin bar shows the progress and the next available scan.
- The **GoldPilot** tab lists the bargains below vendor price and buys them in one click with price insurance: if the server asks for more, the purchase cancels itself. For gear it buys the whole cheapest auction; with **Shift**, a single unit.
- **GP Compras** is the shopping list: max price per unit and units left, with an alert when something drops below your max.
- **GP Ganancias** and the **Profits** page summarise what was invested, what was sold to the vendor, the profit, the return and the losses per day, week and month.
- The window keeps Now, Inventory, Trading, Zones and Settings. Each detail, in [docs/USO.md](docs/USO.md).

## Coming from AHBot

GoldPilot absorbs AHBot: the two addons are no longer needed. Leave **AHBot active** on the first login so the game loads its data; GoldPilot imports its shopping list, its profit log and its blacklist once, and says so in chat. After that, disable it: if both are active at the same time, both query the auction house and overwrite each other.

## Development

The game's test copy is a junction `AddOns\GoldPilotDev` that points to the repo root, with its own `GoldPilotDev.toc` (generated with `python tools/toc_dev.py`, ignored by git; run it again if the TOC file list changes). It lives alongside the published CurseForge copy (`AddOns\GoldPilot`), but only one of the two must be active at a time because they share SavedVariables. Mounting or unmounting it requires the game to be closed. Tests: `python tests/run.py`.

## Credits and license

**GoldPilot Forever** is developed and maintained by **WarCrafted**.
Copyright (C) 2026 WarCrafted.

License [WNCL-TP-1.0](LICENSE): you may use it, study it, modify it and share it for free for non-commercial purposes. Selling it or any commercial use requires written permission. It only covers our own material; third-party components keep their license.

Copies and forks must keep this attribution and link to https://github.com/warcrafted-server/goldpilot.

Game data from World of Warcraft (c) Blizzard Entertainment; unaffiliated project.

### Third-party material

| Component | Author | License | Link |
| --- | --- | --- | --- |

The published package contains no third-party material. The node seeds generated from wowdata (with Questie data) are only used locally, in `Data/Local/`, and are not published.
