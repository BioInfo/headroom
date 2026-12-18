# meter.json

`meter.json` is the one file other tools read from Headroom. It holds one flat row per quota window for every provider Headroom tracks, plus the peak-hours state for each provider.

## Where it lives

`~/Library/Application Support/Headroom/meter.json`

The Headroom app writes it atomically after every refresh, so a reader never sees a half-written file. The CLI prints the same document with `headroom meter --json`. The CLI does not poll z.ai, so z.ai rows are missing from CLI output.

To read it from another host:

```
ssh macbook cat "Library/Application Support/Headroom/meter.json"
```

## Versioning

`schema` is 1. Within a schema, fields are only ever added. Removing a field or changing what one means bumps `schema`. Readers must ignore keys they do not know.

## Staleness

Each row's `ts` is the provider's own reading time, not the time the file was written. A row is stale when `now - ts > stale_after_s`. Use the row's `stale_after_s`; the top-level value is the floor. A row whose `status` is anything other than `ok` is not a fresh reading, whatever its `ts` says.

A provider or window that has no row is unknown. Never treat a missing id as zero usage.

## Keys

Top-level keys:

| Key | Type | Nullable | Meaning |
|---|---|---|---|
| `schema` | integer | no | Schema version, currently 1. |
| `written_at` | ISO-8601 UTC | no | When the app wrote the file. |
| `host` | string | no | Name of the machine that wrote it. |
| `stale_after_s` | number | no | Floor for staleness, in seconds (900). |
| `rows` | array of rows | no | One row per quota window. |
| `use_next` | array of entries | no | Providers ranked by which to use next, best first. Empty when nothing qualifies. See Use next. |

Row keys:

| Key | Type | Nullable | Meaning |
|---|---|---|---|
| `id` | string | no | Unique row id. See Ids and windows. |
| `provider` | string | no | Provider id, such as `claude`, `zai`, `kimi`. |
| `plan` | string | yes | Subscription plan name, when the provider reports one. |
| `window` | string | no | `5h`, `weekly`, `monthly`, `plan`, `credit` or `other`. |
| `used_pct` | number | no | Percent of the window used. Not clamped: it can pass 100 when a provider reports usage over the cap. |
| `window_s` | number | yes | Window length in seconds. |
| `resets_at` | ISO-8601 UTC | yes | When the window resets. |
| `active` | boolean | no | False for a placeholder row that carries no reading. |
| `elapsed_share` | number | yes | Fraction of the window elapsed, 0 to 1. |
| `pace_margin` | number | yes | `elapsed_share` minus used fraction. Positive means ahead of pace (spare quota), negative means burning too fast. |
| `projected_at_reset` | number | yes | Used fraction projected at reset if the pace holds. 1.0 is exactly the whole quota. Null early in a window. |
| `ts` | ISO-8601 UTC | no | The provider's own reading time. |
| `status` | string | no | `ok`, or the provider's error state. Only `ok` is a fresh reading. |
| `authoritative` | boolean | no | True when the number comes from the provider's own dashboard or API. |
| `stale_after_s` | number | no | Seconds after `ts` at which this row is stale. |
| `in_peak` | boolean | yes | True when the provider is in a published peak window now. |
| `peak_multiplier` | number | yes | Quota multiplier now: the peak value in peak, 1.0 otherwise. |
| `peak_ends_at` | ISO-8601 UTC | yes | End of the current peak window. |
| `next_offpeak_at` | ISO-8601 UTC | yes | When off-peak resumes. |
| `next_peak_at` | ISO-8601 UTC | yes | Start of the next peak window. |
| `peak_models` | array of strings | yes | Models the peak rule covers. Null means all models. |

Every key is always present. Absent data is written as `null`. Dates are ISO-8601 in UTC with a trailing `Z`.

## Ids and windows

Ids are `provider.window` for the four standard windows: `claude.5h`, `claude.weekly`, `zai.monthly`, `kimi.plan`. A meter that is not one of those gets a slug of its label, for example `claude.weekly-fable`, and its `window` is `other` (or `credit` for a dollar balance with no window). If two ids collide, the later one gets `-2`, `-3` and so on.

`claude.5h` can be a placeholder. When Claude is `ok` but reports no 5-hour window, Headroom writes a `claude.5h` row with `active` false and `used_pct` 0. It means "no 5-hour usage reported right now", not a measurement. Filter on `active` before reading its `used_pct`.

## Peak fields

Some providers publish hours when quota is charged at a multiple. The peak keys describe that, computed from the schedule below at write time.

For a provider with a published schedule, `in_peak` is true or false and `peak_multiplier` is the multiplier now. For a provider with no published rule, every peak key is `null`. Null means no published rule, not off-peak. A provider that publishes a schedule with no peak hours (Claude) reports `in_peak` false and `peak_multiplier` 1.

The z.ai multiplier is for the credits plan sold since 2026-07-30 (off-peak 0.5x, peak 1x of the standard rate). Legacy z.ai plans charge per model and pay about 3x at peak against off-peak; Headroom cannot yet tell the two plan types apart, so treat 2.0 as a floor. In US Eastern, the z.ai window is 01:00 to 05:00 on weekdays.

| Provider | Peak hours | Days | Multiplier | Models | Source |
|---|---|---|---|---|---|
| zai | 14:00 to 18:00 Asia/Singapore | Monday to Friday | 2.0 | all | https://docs.z.ai/devpack/overview |
| opencode | 01:00 to 04:00 and 06:00 to 10:00 UTC | Monday to Friday | 2.0 | deepseek-v4.1-flash, deepseek-v4-pro, deepseek-v4.1-flash-fast | https://opencode.ai/inference/go/v1/models |
| claude | none | none | 1.0 | all | https://www.anthropic.com/news/higher-limits-spacex |

## Use next

`use_next` answers "which plan should take the next job". It ranks providers by how much quota they have left per hour until that quota resets, so a plan whose allowance is about to lapse unused comes first. It does not rank models inside a provider.

A row qualifies when all of these hold:

- `status` is `ok` and `active` is true.
- The row is fresh: `now - ts` is at most the row's `stale_after_s`.
- `window` is `5h`, `weekly`, `monthly` or `plan`.
- `resets_at` is set and in the future.

Per provider, the limiting row is the qualifying row with the least remaining quota, where remaining is `100 - used_pct` floored at 0. A tie goes to the earlier reset. A provider with no qualifying row is left out. A provider whose limiting remaining is under 2 percent is exhausted and also left out.

The score for a provider is:

`score = (remaining / 100) / max(hours, 0.25) / multiplier`

where `remaining` is the limiting row's remaining percent, `hours` is the hours from now until its `resets_at`, and `multiplier` is its `peak_multiplier` (1 when null). The floor of 0.25 hours stops a window about to reset from scoring without bound. Dividing by the peak multiplier ranks a provider lower while its quota is being charged at a multiple.

Entries are sorted by score, highest first. Equal scores sort by provider id, ascending. The array is always present, and it is empty when no provider qualifies.

Entry keys:

| Key | Type | Nullable | Meaning |
|---|---|---|---|
| `provider` | string | no | Provider id. |
| `score` | number | no | The score above. Larger means use sooner. |
| `limiting_id` | string | no | Id of the limiting row. |
| `remaining_pct` | number | no | Percent of the limiting window still unused. |
| `hours_to_reset` | number | no | Hours until the limiting window resets. |
| `in_peak` | boolean | yes | The limiting row's `in_peak`. |
| `peak_multiplier` | number | yes | The limiting row's `peak_multiplier`. |

## Sample

A complete document with two rows: a z.ai row inside a peak window, and a Kimi row with no published peak rule. Both qualify for `use_next`; Kimi ranks first because its smaller reset window leaves more quota per hour and z.ai is in peak.

```json
{
  "host" : "macbookpro",
  "rows" : [
    {
      "active" : true,
      "authoritative" : true,
      "elapsed_share" : 0.42,
      "id" : "zai.weekly",
      "in_peak" : true,
      "next_offpeak_at" : "2026-12-17T10:00:00Z",
      "next_peak_at" : "2026-12-18T06:00:00Z",
      "pace_margin" : 0.12,
      "peak_ends_at" : "2026-12-17T10:00:00Z",
      "peak_models" : null,
      "peak_multiplier" : 2,
      "plan" : "max",
      "projected_at_reset" : 0.71,
      "provider" : "zai",
      "resets_at" : "2026-12-21T00:00:00Z",
      "stale_after_s" : 900,
      "status" : "ok",
      "ts" : "2026-12-17T08:30:00Z",
      "used_pct" : 30,
      "window" : "weekly",
      "window_s" : 604800
    },
    {
      "active" : true,
      "authoritative" : true,
      "elapsed_share" : null,
      "id" : "kimi.plan",
      "in_peak" : null,
      "next_offpeak_at" : null,
      "next_peak_at" : null,
      "pace_margin" : null,
      "peak_ends_at" : null,
      "peak_models" : null,
      "peak_multiplier" : null,
      "plan" : null,
      "projected_at_reset" : null,
      "provider" : "kimi",
      "resets_at" : "2026-12-19T00:00:00Z",
      "stale_after_s" : 900,
      "status" : "ok",
      "ts" : "2026-12-17T08:30:00Z",
      "used_pct" : 55,
      "window" : "plan",
      "window_s" : null
    }
  ],
  "schema" : 1,
  "stale_after_s" : 900,
  "use_next" : [
    {
      "hours_to_reset" : 39.4833,
      "in_peak" : null,
      "limiting_id" : "kimi.plan",
      "peak_multiplier" : null,
      "provider" : "kimi",
      "remaining_pct" : 45,
      "score" : 0.011397
    },
    {
      "hours_to_reset" : 87.4833,
      "in_peak" : true,
      "limiting_id" : "zai.weekly",
      "peak_multiplier" : 2,
      "provider" : "zai",
      "remaining_pct" : 70,
      "score" : 0.004001
    }
  ],
  "written_at" : "2026-12-17T08:31:00Z"
}
```
