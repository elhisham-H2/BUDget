# BUDget web

React, TypeScript and Vite. Follows `../shared/SPEC.md` and uses the calculations in `../shared/calc`.

## Run it

Needs Node 22 or later.

On a Mac, double-click `start.command`. Or run:

```sh
npm install
npm run dev
```

Open the address it prints. Choose **Use on this device only** to try it without an account.

| Command | Purpose |
|---|---|
| `npm test` | Shared calculation cases, money, CSV and translations |
| `npm run build` | Type check and production build |
| `npm run preview` | Serve the production build, with offline support |

## Accounts and sync

Copy `.env.example` to `.env.local` and add your Firebase settings. To use the emulators instead, set `VITE_USE_EMULATORS=true` and run `npm run emulators` from the repository root.

To check accounts and sync with a throwaway database, double-click `test.command` in the repository root. To update the live site, use `deploy.command`.

## Layout

| Path | Purpose |
|---|---|
| `src/model.ts` | Record types and form fields |
| `src/store/` | Saving to this device or to Firebase, behind one interface |
| `src/csv.ts` | Reading bank files and spotting repeat imports |
| `src/i18n.ts` | English and Arabic text |
| `src/views/` | Screens |
