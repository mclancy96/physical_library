# Millian Library

Our home library: a catalog of the books on our shelves, who has borrowed what, and what everyone is reading. It runs on the UGREEN NAS in Docker, works on the iPhone (bottom tab bar, add to Home Screen) and the desktop, and keeps working offline when you're away from home.

- **Catalog:** search by title, author or ISBN; filter by what you're reading, have read, liked or lent out; sort by title, author, Dewey number and more. Authors, genres and Dewey "shelves" each have their own pages.
- **Adding books:** scan the barcode with the phone's camera, look up an ISBN or Open Library ID, or type it in. Details and covers come from [Open Library](https://openlibrary.org).
- **LibraryThing import:** bring in your whole LibraryThing collection, including reading dates and ratings, and import again later without making duplicates.
- **Lending:** borrow and return, reservations with a waiting list, loan lengths and limits set in Settings, and lending history.
- **Reading:** status, page you're on, start and finish dates, a rating and notes for each book, per person.
- **Members:** everyone signs in with a name or email and password. Admins manage members, settings and imports.
- **Offline:** search the whole catalog with covers, check "do I own this?" by scanning a barcode in a bookshop, queue books to add, and update your reading. Everything syncs when the phone reaches the NAS again.

Built with Rails 8.1, SQLite and the Playbook design system (bundled into the app, so no CDN is needed and it works offline).

## Who can do what

- **Members:** browse books, authors, series, genres and shelves; like, read-track, rate, borrow and reserve books; check a scanned barcode against the library (online or offline); change their own name, email and password.
- **Admins:** everything that writes books, authors, series, genres, publishers, shelves or other members: adding, editing and deleting books, fetching covers, managing series, importing, settings, members and the ISBN audit. Books queued from the offline scanner by a non-admin are ignored when they sync.

## ISBN audit

**Me → ISBN audit** (`/audit`, admins only) lists books with no ISBN and books whose ISBN fails the check-digit test. Each row links to the book's edit page, plus an Open Library search to find the number.

## Publishing the image to Docker Hub (one-time setup)

`.github/workflows/docker.yml` runs the tests on every push and pull request. Pushes to `master` (and manual runs) also publish `mclancy96/physical_library:latest` to Docker Hub.

1. On Docker Hub, create a repository named `physical_library`.
2. Create a Docker Hub access token with Read & Write permission (Account settings → Personal access tokens).
3. In this GitHub repo, go to Settings → Secrets and variables → Actions and add:
   - `DOCKERHUB_USERNAME`: your Docker Hub username
   - `DOCKERHUB_TOKEN`: the token
4. Run it from Actions → **Test & publish Docker image** → **Run workflow**, or push to `master`.

## Running on the UGREEN NAS

The setup is two containers, like the Pimsleur app:

- **`library`**: the app, at `http://<nas-ip>:3002` on your home network. (3000 and 3001 are already taken.)
- **`library-tailscale`** (optional): [Tailscale](https://tailscale.com), which gives the app the HTTPS address `https://library.<your-tailnet>.ts.net`. You need it for offline mode and camera scanning on the iPhone, because Safari only allows both on HTTPS sites.

Everything the app stores lives on the SSD (`/volume2`).

### 1. The app container

In the UGOS **Docker** app: **Image** → search for and download `mclancy96/physical_library` → **Create container**.

| Setting | Value |
| --- | --- |
| Container name | `library` |
| Network | bridge (default) |
| Port | Local `3002` → Container `3000` |
| Volume (read/write) | `/volume2/docker/library` → `/rails/storage` |
| Environment | `TIME_ZONE` = `Eastern Time (US & Canada)` |
| | `HARDCOVER_TOKEN` = your Hardcover API token (optional, fills in book series and missing covers) |
| Restart policy | Unless stopped |

Create the empty `/volume2/docker/library` folder first. Then open `http://<nas-ip>:3002` and create the first account, which becomes the admin. The first start takes a few extra seconds while it loads the Dewey Decimal classes.

### 2. The Tailscale container (HTTPS and access away from home)

Tailscale is already set up for the Pimsleur app, so this is the same container with different names:

1. **Folder and config file:** create `/volume2/docker/library-tailscale` and upload [`tailscale/serve.json`](tailscale/serve.json) from this repo into it. It forwards HTTPS to port 3002. Keep `${TS_CERT_DOMAIN}` as it is.
2. **Container:** **Image** → `tailscale/tailscale` → **Create container**.

   | Setting | Value |
   | --- | --- |
   | Container name | `library-tailscale` |
   | Network | **host** |
   | Ports | none |
   | Volume (read/write) | `/volume2/docker/library-tailscale` → `/var/lib/tailscale` |
   | Environment | `TS_HOSTNAME` = `library` |
   | | `TS_STATE_DIR` = `/var/lib/tailscale` |
   | | `TS_SERVE_CONFIG` = `/var/lib/tailscale/serve.json` |
   | | `TS_USERSPACE` = `true` |
   | Restart policy | Unless stopped |

3. **Sign in:** open the container's **Log** and use the `https://login.tailscale.com/a/…` link (or set `TS_AUTHKEY` for the first start).
4. **Keep it signed in:** Tailscale admin console → **Machines** → `library` → `…` → **Disable key expiry**.
5. **iPhone:** with the Tailscale app switched on, open `https://library.<your-tailnet>.ts.net` in Safari, sign in, and tap Share → **Add to Home Screen**.

### Or: as a Docker Compose project

`docker-compose.yml` defines the same two containers. Put `serve.json` in the Tailscale folder first, then use UGOS's **Project → Create** or `docker compose up -d` over SSH. To skip Tailscale, delete the `tailscale` service.

**Updating:** pull the new `mclancy96/physical_library` image and recreate the `library` container. Your data is kept.

**Backups:** the database (`production.sqlite3`), cover images and the app's secret key are all in `/volume2/docker/library`. Include that folder in your NAS backups.

**Needs attention:** the old ISBN audit (account menu, admins) now also lists books with no cover, no page count, no author or no Dewey class, each with an Edit button (and Find cover, or a Search Open Library link, where they help). Each list shows the first 50; "Show all" opens the rest.

**My collections:** anyone can put a book in their own groups ("Cookbooks", "Kids", "Re-read this summer") from the book's page. The groups are private to you. Filter the book list by one (Account → My collections), narrow "Pick something for me" to one, and search them offline. Deleting a collection never deletes books.

**Missing books in a series:** with `HARDCOVER_TOKEN` set, an admin can press **Find missing books** on the imports page (or **Check for missing books** on one series page). It matches each series to Hardcover and asks which books the series should have, one request a series, three seconds apart (about five minutes for a hundred series, well inside Hardcover's free limits). Hardcover lists every edition and translation, so only the original books at each whole number are kept (novellas at 0.5 and box sets are left out). A series page then shows the books you don't have as dotted, light-grey cards with a faded cover; an admin can **Add to wishlist** (the book, its author and series place are created, and the cover fetched) or **Hide** one they don't want. Wishlist books use the same dotted look. A series is asked about once; **Re-check lists older than a month** refreshes them. Covers on the dotted cards are loaded straight from Hardcover's image site, so they need a connection.

**Lending to people who aren't members:** on a book's page, an admin can type a name under "Lend to someone else" (names used before are suggested). The loan shows up in Lending like any other, with the due date from Settings, and is kept in the book's lending history. No per-person limit applies to them.

**Pick something for me:** on Home and in the account menu. It offers a book you haven't started that's on the shelf right now, chosen to be like the ones you've enjoyed: more by an author, the next book in a series you're reading, the same genres, the same Dewey area. Books you finished and rated highly, or liked, count most; ones you rated low or gave up on count against. It says why it chose each book. With nothing read yet it picks at random. You can narrow it by genre, shelf or length, and "Not this one" gives the next best.

**Possible duplicates:** an admin can open **Possible duplicates** (account menu) to see authors, genres, publishers and shelves whose names look alike, such as "J. R. R. Tolkien" and "JRR Tolkien". Pick the spelling to keep and press Merge: every book and series that used the others moves to it, and the others are removed. Any two can be merged by hand at the bottom of the page, and an author's edit page has a Merge box too. Books with the same title and author are listed for you to clean up by hand, never merged automatically.

**Download a backup:** an admin can go to Admin → Imports → **Back up everything** for one zip with a consistent copy of the database and every cover image. It's safe to take while the app is running, and it is checked before it downloads. It holds everyone's sign-in details, so keep it private. To restore, stop the container, copy `production.sqlite3` and the contents of `storage/` from the zip into `/volume2/docker/library` (keep the `secret_key_base` file that's already there), then start it again.

**If the app can't start or save:** it runs as user ID 1000 inside the container. If the log says "permission denied" or "readonly database", give everyone read/write on the storage folder, or run the container as root (in compose: `user: "0:0"`).

### Options (environment variables)

| Variable | Default | Purpose |
| --- | --- | --- |
| `TIME_ZONE` | `Eastern Time (US & Canada)` | Due dates and "today" |
| `HARDCOVER_TOKEN` | *(optional)* your Hardcover API token | Fills in book series and missing covers (see below) |
| `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `MAIL_FROM` | unset | Send password-reset emails (e.g. Gmail with an app password). Without these, reset links are written to the container log (`docker logs library`), and an admin can set a new password in Members |
| `SECRET_KEY_BASE` | auto-generated | Generated on first boot and saved in the storage folder if you don't set it |
| `REMINDERS` | on | Set to `off` to stop the due-date reminder scheduler |
| `VAPID_SUBJECT` | `mailto:admin@example.com` | Contact sent to push services with reminders. Set your own address if you want; nothing personal is sent by default |
| `RAILS_FORCE_SSL` / `RAILS_ASSUME_SSL` | `false` | Turn on if you put it behind your own HTTPS reverse proxy |

The NAS needs internet access to look books up and download covers: `openlibrary.org`, `covers.openlibrary.org`, and `archive.org`, which is where Open Library stores its cover images. With a Hardcover token it also needs `api.hardcover.app` and `assets.hardcover.app` (covers).

## Everyday use

- **Layout:** a list on phones and a cover grid on larger screens (switch with the toggle; it's remembered). Filter chips cover Reading, Read, Unread, Liked, Lent out, No cover and Wishlist, and more books load as you scroll. Search updates as you type and also matches series, shelf and publisher.
- **Dark mode:** Account → Appearance (System, Light or Dark).
- **Wishlist:** books you don't own yet. LibraryThing wishlist rows are imported this way. They're kept out of the normal lists and counts, but searchable, and the offline "Do I own this?" scan says "On your wishlist".
- **Reading goal and stats:** set a yearly goal under Account. Home shows progress, and **Stats** has books per year, top authors and genres, and page totals.
- **Export:** Account → Export downloads your whole catalog as CSV.
- **Scanning several books:** on Scan, turn on **Keep scanning** to add a stack of books in a row (admins add; members just check), with Undo for each.
- **Due-date reminders:** under Account → Due-date reminders, turn on notifications and pick the time. You're told once a day when a book is overdue or due soon, or when a book you reserved is back, and nothing is sent on days with nothing to say. They need the Home Screen app over HTTPS, and the container must reach `web.push.apple.com` (and `fcm.googleapis.com` for other devices). Tapping a reminder away from home needs Tailscale connected. The signing keys are created on first start and kept in the storage folder (`vapid_keys.json`).

## Importing from LibraryThing

1. On librarything.com: **Your books** → **More** → **Import/Export** → **Export**, and download the CSV, tab-delimited or JSON file.
2. In the app (as an admin): your name → **Import from LibraryThing**, choose the file, and import. It runs in the background; the page shows progress.

What comes across:

| LibraryThing | Here |
| --- | --- |
| Title, authors, ISBNs, publisher, year, pages, language, copies, acquired date | Book details |
| Tags (or genres in the JSON export) | Genres |
| Dewey Decimal (+ wording) | Dewey class |
| Other call number | Shelf location |
| Series in the title, like `Final Offer (Dreamland Billionaires, 3)` | Series and book number (the title is cleaned up) |
| Date started / date read / rating / "Currently reading" collection | Your reading history |

**Authors, series and other links.** Books point at real records, never at typed text. The book form has searchable dropdowns: authors and genres (several allowed; the first author is the main one), series, publisher and shelf. Type a name that isn't there and choose **Add …** to create the record on the spot. A series has its own authors too (set on its New/Manage page; a new series starts with the authors of its first book). Publishers and shelves are records so a name is spelled, and renamed, in one place.

Importing and scanning only have names, so they match them to existing records instead: authors by a cautious fuzzy match ("Tolkien, J.R.R.", "J. R. R. Tolkien" and "JRR Tolkien" are one author; "Dostoyevski" finds "Dostoyevsky"; accents and "Last, First" order don't matter). It never guesses between several candidates, and "Stephen King" and "Steven King" stay separate. Each import's log lists the fuzzy matches it made, so a wrong merge is easy to spot.

Series: admins can manage them from any series page (**Manage**): rename, set each book's number, take books out, merge duplicates into one series, or delete a series (its books stay). A series with no books left disappears on its own. LibraryThing's export has no series column, but many titles carry one. Titles ending in a numbered series (`(Series, 3)`, `(Series Book 3)`, `(Series #3)`) are split into the title, a series and a position. A title with a series but no number, like `(A Song of Ice and Fire)`, is left alone, since it can't be told from `(Penguin Classics)`; add those by hand on the book's edit page. Authors with a contributor role (translator, editor, illustrator) aren't imported as authors, and a book listed twice becomes two copies.

**Series from Hardcover (optional).** For the rest, the app can ask [Hardcover](https://hardcover.app), a free book site with curated series data. Make a free account, copy your token from Settings → API (the part after `Bearer`), and set it as `HARDCOVER_TOKEN`. Then either tick "Look up missing series" when importing, or use **Look up series** on the imports page. It is deliberately gentle with Hardcover's free limits (60 requests a minute, 5,000 a day): ISBNs go in batches of 50, three seconds apart, it waits when told to slow down, and it stops if the daily allowance runs low. A library of about 1,150 books takes roughly 23 requests, once. New books are checked when you add them, and each book is asked about once, whether or not Hardcover knows it. To pick up newer Hardcover data later, use **Re-check books without a series or number** on the imports page (about 15 requests for 700 books); it fills in gaps only. On a book's page, an admin can use **Refresh cover & series** to fetch a fresh cover from Open Library and replace the series with Hardcover's answer. The imports page also has **Fetch missing covers** and **Replace all covers**; covers download about one book a second in the background, and a failed download never removes the cover you already have. A series you set yourself, or that came from the title, is never replaced. When a book is in several series, reading-order and collection lists are skipped and the biggest series wins. Tokens expire after a year, so if lookups stop with a "rejected the token" message in the log, make a new one.

**Covers from Hardcover (optional).** With the same token, a book Open Library has no cover for gets one from Hardcover (about 37 of 40 books in a test had one). Open Library is always tried first, and Hardcover only fills a missing cover: it never replaces a cover you already have, even under **Replace all covers**. A single book (just added, or **Refresh cover & series**) costs one request; **Fetch missing covers** and imports ask in batches of 50, paced like the series lookup. Without a token nothing changes.

Books only in the Wishlist or "Read but unowned" collections are skipped. Importing again matches books by LibraryThing id, then ISBN, then title and author, and only fills in details that are blank, so edits made here are kept. Covers are downloaded from Open Library afterwards, in the background.

## Offline mode

Whenever the app is open with a connection to the NAS, it saves the catalog (with cover thumbnails) on the phone, at most every 10 minutes. When the NAS can't be reached, the app switches to the offline view:

- **Catalog:** search everything by title, author, shelf, Dewey class or ISBN, and filter by what you've read.
- **Do I own this?:** scan a barcode or type an ISBN. If it's not in the library, tap **Add it when I'm back home** to queue it.
- **Your reading:** change a book's status, page and rating.
- **Waiting to sync:** lists what's queued.

When the phone can reach the NAS again, queued books are looked up on Open Library and added (or added as "missing details" if they can't be found), and reading updates are applied unless something newer was saved in the meantime. The **Account** page shows when the catalog was last saved and what's waiting.

Offline mode and the camera scanner need the HTTPS (Tailscale) address and work best from the Home Screen icon: iOS can clear saved website data for sites you haven't opened in a few weeks, but not for Home Screen apps.

## Members and settings

- The first account is the admin. Admins add members (Members → **Add member**), make other members admins, reset passwords, change the lending settings and import from LibraryThing. There's always at least one admin.
- Everyone can borrow, reserve, like books and track their own reading, and edit their own name, email and password under **Account**.
- Settings: loan length, how many books each member can borrow, how long reservations last, how many reservations each member can have, and whether people can create their own accounts (off by default).
- Every book, author, loan, reservation and reading record stores who created it and who last changed it.

## Development

```sh
bundle install && yarn install
bin/rails db:prepare      # creates the database and loads the Dewey classes
bin/dev                   # Rails server + esbuild + sass watchers, http://localhost:3000
bundle exec rspec
bin/rubocop
```

## Developing: Playbook (the design system)

The whole app uses [Playbook](https://github.com/powerhome/playbook); Bootstrap is gone. Every dropdown of real records
(authors, genres, series, publishers, shelves, members, collections) is a searchable Playbook dropdown with a clear button
and a height limit. Use `record_dropdown` (a form field) or `record_dropdown_tag` (a plain field) from `LookupHelper`;
they submit record ids, never names.

**How the pages are built**

- **`UiHelper`** wraps Playbook's markup around normal Rails inputs, so field names, ids and values are unchanged:
  `ui_text`, `ui_area`, `ui_select`, `ui_checkbox`, `ui_toggle` (form builder) and `ui_text_tag`, `ui_select_tag`,
  `ui_check_tag`, `ui_radio_tag` (plain). Buttons, badges, alerts and icons are `ui_btn(:primary, size: :sm)`,
  `ui_badge`, `ui_alert`, `ui_icon`.
- **Layout and spacing** use Playbook's utility classes (`display_flex`, `gap_sm`, `mb_xs`, `p_sm`, …). Playbook has no
  grid, alert or navbar, so `app/assets/stylesheets/_ui.scss` supplies a small layer: a 12-column `.ui-row`/`.ui-col-*`
  grid, the top bar, bottom tab bar, menus, dialogs, toasts, tables and pagination, plus the theme variables (`--ui-*`)
  and a minimal reset. Keep that file small; use a Playbook class when one exists.
- **Headings:** Playbook only styles `pb_title_1` to `pb_title_4`; `ui-title-lg` makes a compact section heading.
- **JavaScript-built screens** (offline mode, scanner) use `app/javascript/lib/ui.js`: `icon()`, `btn()`, `badge()`,
  `alertBox()`, `textField()`, `selectField()`. The SVGs are bundled into the script (`--loader:.svg=text`).
- **Dark mode** is a `dark` class on `<html>`, set before paint by `shared/_theme` and kept in step by `lib/theme.js`.

Playbook needs more than the gem. These are the pieces, and why:

- **`gem "playbook_ui"`** gives the `pb_rails(...)` helpers (`helper Playbook::PbKitHelper` in `ApplicationController`)
  and, through its engine, puts `playbook.css` on the asset path.
- **The kit JavaScript is bundled by esbuild**, not loaded from the gem. The gem's `playbook-rails.js` is an ES module
  that imports `./chunks/*.js` by relative path, and Propshaft renames files with a digest, so those imports 404.
  Instead `app/javascript/playbook.js` imports `playbook-ui/dist/playbook-rails.js` from the npm package (same version as
  the gem) and esbuild writes one file. The kits also import React, so `react`, `react-dom` and `react-is` (17) are
  dependencies. `bin/rails assets:precompile` builds it through the normal `yarn build`.
- **Icons are local SVG files.** `config.icon_path = "app/assets/icons"`. A kit asks for an icon by name (`times`,
  `chevron-down`, …) and, when no matching `.svg` is there, silently falls back to a Font Awesome webfont this app doesn't
  load, so the icon is just missing. When a new kit shows a blank icon, copy that name's SVG from
  `@fortawesome/fontawesome-free` (`svgs/solid/`) into `app/assets/icons`.
- **Layout:** `shared/_head` loads `playbook` before the app stylesheet (so ours wins) and the `playbook` script.
- **Dark mode:** Playbook turns on dark styles with a `dark` class on the kit. `record_dropdown_controller.js` keeps that
  class in step with the app's theme, and `_playbook.scss` points the dark colours at the app's own greys (Playbook's
  rules use `!important`, so ours do too).
- **Adding on the spot:** the "Create …" row of a dropdown with a `kind` makes the record through `POST /lookups` and
  swaps the typed text for the real record, so only ids are ever submitted.
- Options are `{ id:, label:, value: }`. The **id** is what the form submits.

## Developing: SQLite migrations

On SQLite, Rails' `remove_column` and `add_reference(..., foreign_key: true)` / `add_foreign_key` rebuild the whole table, and dropping the old table fires `ON DELETE CASCADE` / `SET NULL` on everything that points at it. On `books` that silently empties author links, genres, reading history, likes and loans. Add columns with `add_column` (or `ALTER TABLE … ADD COLUMN … REFERENCES …`) and drop them with `ALTER TABLE … DROP COLUMN`, which change the table in place, and always migrate a copy of real data and compare row counts before shipping a migration.
