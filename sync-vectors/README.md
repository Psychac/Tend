# Sync contract scenarios

Shared test cases for Tend's server contract (tech spec TX89): what `push` accepts or refuses, and what `pull` returns to whom. Each file is one scenario: people push changes, call server functions and pull, and each pull's result is checked.

The same files run against `FakeSyncServer` (`packages/tend_data/test/sync_vectors_test.dart`) and against the real `push` and `pull` functions on a local Supabase (TX88). That is what keeps the fake honest: the phone's sync engine is tested against the fake, so the fake must behave like the server.

## A scenario

| Field      | What it holds                                                    |
| ---------- | ---------------------------------------------------------------- |
| `title`    | What it shows, in plain words                                    |
| `rules`    | The rule IDs it exercises (tech spec TX, domain spec)            |
| `profiles` | People and their display names, created before the first step   |
| `steps`    | In order; each has `as` (who does it) and one of the kinds below |

**Ids.** `@name` stands for an id: `@u1` a person, `@i1` an item, `@e1` an entry. The fake uses the name as it is (`u1`); the real runner maps each name to a UUID, the same one everywhere in the file. A name inside a string is replaced too, so `"@i1:@u1"` is an `item_access` id. `$name` is a value saved by an earlier step.

**Steps**

- **`push`**: a list of changes, `{"table", "id", "op", "data"}`, sent as one push. `op` is `put`, `patch`, `delete` or `call` (tech spec 9.3). With `"refused": "<SQLSTATE>"` the push must be refused with that code (and, with `"change": n`, at that change); otherwise it must succeed.
- **`call`**: a server function the app calls directly (`create_invite`, `accept_invite`, `leave_pairing`) with `args`. `"save": "name"` keeps its result for `$name`.
- **`pull`**: `"start"` pulls everything; `"last"` pulls from where this person's previous pull stopped. Every page is pulled. Without `expect`, it only moves the cursor.

**Row templates.** In `data`, `"$template": "item"` starts the row from `templates.json` and adds the other fields on top, so a scenario names only what matters and the real server still gets complete rows. JSON columns (`schedule`, `tracks`, `policy`, `rule`, `value`) are JSON text, as on the phone (TX16).

## Expected results

`expect.rows` maps each local table to the rows the pull must return. Every table with rows must be listed, and no other: `{}` means nothing. Each expected row lists only the columns that matter. It is matched by `id` if it has one, and otherwise by its columns. The number of rows must match too.

- `"<absent>"`: the column must not be sent at all (the privacy rules, TX27).
- `"<present>"`: it must be sent and not be null (for values the server makes, like times).
- Numbers compare by value (`1` and `1.0` are equal).
- JSON text (an object or a list, as in `schedule`) compares by meaning: Postgres keeps JSON as `jsonb`, so key order and spacing may change on the way back.

`expect.removals` lists every removal the pull must return: `{"table", "id"}`, and `item_id` when it matters. `item_purged` means the whole item is gone; `item_access` means the person may no longer read that item.
