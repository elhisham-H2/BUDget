# Shared

| File | Purpose |
|---|---|
| `SPEC.md` | The contract every app must follow |
| `test-cases.json` | Fictional data and expected results |
| `calc/` | Reference calculations and tests |
| `firestore.rules` | Security rules |
| `rules-tests/` | Security tests, run against the Firebase emulator |

## Run the tests

From the repository root:

```sh
npm install
npm run test:calc
npm run test:rules
```

`test:calc` needs Node 20 or later. `test:rules` also needs Java 25 or later. Neither needs a real Firebase project.
