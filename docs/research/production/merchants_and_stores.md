# Merchants and the warehouse stock policy

Evidence tags: **[V]** code read at an address in Cultures.exe; **[D]** installed game data;
**[M]** manual (section); **[I]** inferred; **[U]** unknown, with a lead; **[A]** guessed value.
Addresses are Cultures.exe VAs (linear capstone disassembly of the installed exe, scratch
analysis, not kept). This report extends `spec_production.md` §4 and corrects it where noted
(§9). Nothing here was measured in the running game.

## 1. Data structures

### 1.1 Store record (one per completed storage building) [V]

Pool `0x4bd870`, 0xac bytes, index at `house+0x68`, created by 0x45d5c7 (called at 0x4192f3 when
the house is completed). The getter 0x41a4c8 returns null unless the house is a store (0x419dff,
`State` bit 8) **and** operational (`[house]&8`). So a store under construction has no stock at all.

| Offset | Field | Init (0x45d5c7) |
|---|---|---|
| +0 | house id (u16) | |
| +2 | player (u8) | house owner |
| +4 | capacity (u16), **one value used for every good** | `Level × 100` (0x45d625..0x45d62f) |
| +6 | count[27] (u16) | 0 |
| +0x3c | demand[27] (u8, 0..20), "items required" | 0 |
| +0x57 | required[27] (u8, 0..255) | 0 |
| +0x72 | minimum[27] (u8, 0..255) | 0 |
| +0x8d | trade offer[6], 4 bytes each: `[0]` good the store gives, `[1]` good it wants, `[2]` count given, `[3]` count wanted | `ff ff 1 1` (0x45d7c0) |
| +0xa8 | serial | |

Accessors [V]:

| Proc | Meaning |
|---|---|
| 0x45d697 `has_room(g, n)` | `count[g] + n <= capacity` |
| 0x45d6b8 `demand_bump(g)` | `demand[g] += 1` while `< 20` |
| 0x45d6ce `required_add(g, d)` | `required[g] = clamp(required[g] + d, 0, 255)`, d a signed byte |
| 0x45d704 `minimum_add(g, d)` | same for `minimum[g]` |
| 0x45d73a `ratio_step(slot, dir)` | moves offer slot's ratio one notch, range 8:1 .. 1:8 (dir > 0: `[2]` down to 1, then `[3]` up to 8; dir ≤ 0: the mirror) |
| 0x45d784 `need(g)` | `max(demand[g], required[g])` |
| 0x45d7a2 `takeable(g)` | `max(0, count[g] − minimum[g])` |
| 0x45d7d0 | offer is set: not (`[0] == ff` and `[1] == ff`) |
| 0x45d7e2 | two offers are equal (all four bytes) |

0x419bbb (on house completion, 0x419327) zeroes count, demand and required. It does not touch
minimum, which the record creation already zeroed [V].

### 1.2 Merchant record (one per merchant) [V]

Pool `0x4bd868`, 0x2c bytes, index at `creature+0x4a`. It is created by 0x45c301 when a creature
of MasterJob 72 appears (0x41161b) or takes the merchant job (0x45a882), and freed at 0x411812.

| Offset | Field | Init |
|---|---|---|
| +0 | player | creature's player (`creature+3`) |
| +2 | creature id | |
| +4 | serial | |
| +8..+0x11 | cart[10]: good per slot, `ff` empty | all `ff` |
| +0x12..+0x1b | slot tag[10]: index (0/1) of the post the slot's good is for | 0 |
| +0x1c, +0x20 | post[2]: 4 bytes each, house id at +2 (+0x1e, +0x22) | id `ffff` |
| +0x24 | current post index (0/1) | 0 |
| +0x26 | trade agreement: `[0]` good he receives, `[1]` good he pays with, `[2]` count received, `[3]` count paid (same layout as a store offer) | `ff ff 1 1` |

## 2. The merchant

### 2.1 Assignment [V/M]

- The merchant (`merchant_trainee`, MasterJob 72) has no workplace. His ring has Assign first /
  second trading post, Clear first / second, Show post, and Change trade agreement when a post
  belongs to another player [V: `interface/settler_window_ring.md` row D; M 14.4.11].
- Assign post: ring button 11021/11022 (0x44a3dd/0x44a3f7) enters picking mode 3 with the post
  slot. Clicking a house issues command 23 (0x432c43 → handler 0x42d352). It stores the house id
  in `post[slot]` after checking that the creature is a merchant and the house serial matches.
  When the house belongs to another player and the local player issued the command, the
  trade-agreement window opens (0x42d3c4, id 11020).
- Clear post: command 24 (0x42d3dd) sets `post[slot] = ffff`.
- Set trade agreement: command 25 (0x42d2ef) copies 4 bytes into the merchant's `+0x26`.
  The window (0x4438c0, 0x44415b) lists the foreign store's set offers, and the merchant's
  agreement is matched against them byte for byte (0x45d7e2) [V].
- A destroyed house is removed from every merchant's posts (0x45c382, called at 0x41839c) [V].
- **Which houses may be picked is [U].** Command 23 checks neither storage nor friendliness.
  A non-store post would make 0x45c7f4 read a null store record, so the picking must filter.
  The manual says any storage building [M 14.4.11.1]. Leads: picking setup 0x432524, hovered
  object resolution 0x4328d9..0x432bf2.

### 2.2 Work loop: task 5 (handler 0x456e6f, table 0x459f68[4]) [V]

The merchant's work task (parent pushes T5 when the merchant has both posts; 0x45ab9d tests
0x45c454) is one trip:

| State | Action |
|---|---|
| 0 | Needs checks (0x4128c3/0x412909, [U] exact meaning), both posts set (0x45c454), target = current post's entry cell (0x45c417 → 0x418a7a). Walk type 1002 "Walk_Merchant_Full" if any cart slot is used, else 1000 "Walk_Merchant_Empty" (0x45c7db, 0x41433f; data [D]). Walk into the house (`+0x104 = 1`, 0x459bca) and clear message 0x14. A failed walk → state ff → message 0x11. |
| 1 | On arrival: state ff, then `merchant_visit` (0x45c46b). On success: experience (0x45b6f8), flip to the other post (0x45c3ef), set the walk type by cart, state 2. On failure the task pops with failure. |
| 2 | Pop with success (0x452b1a). The parent pushes the next trip. |

- **No load/unload delay**: the exchange is instant on arrival. The PickUp/Drop animations
  (1002/1003) the creature declares are not played on this path [V for task 5; I that nothing
  else plays them].
- Experience: one `JobEducationValue` per successful visit. Level 7 has value 1, and there is no
  merchant master type, so this only feeds the bonus-point path every 100 visits [I from
  `spec_production.md` §2.5 and job-data].
- Needs: food and sleep only [M appendix]. Walking cost is halved for merchants whether or not
  they wear shoes (0x45baab) [V: `needs/notes.md`].
- **Equipment 4 (shoes)** [D]: the merchant may take shoes (mask 4). The halving does not stack
  (one `/2`), so shoes give a merchant nothing on walking cost [V, `needs/spec_needs.md`];
  durability wear is still [U].

### 2.3 `merchant_visit` (0x45c46b) [V]

```
post = posts[cur]; if post unset: fail
if neither post is foreign (0x45ca21: house player != merchant player):     # haul mode
    unload(cur); load(cur); succeed
house = post house; if house gone: fail
if not friendly(merchant player, house player) (0x41c29e: same player or attitude >= 70):
    clear posts[cur]; fail
store = store record(house)
if agreement unset: message 0x13 (3000); fail
clear message 0x13
if house is foreign: return foreign_exchange(store)                          # 0x45c5aa
# own post in trade mode
if agreement pays with good P: demand[P] += 1, 20 times  (so demand[P] = 20) # 0x45c545
if not home_exchange(store): message 0x14 (3000); fail                      # 0x45c6ea
succeed
```

**Haul mode (both posts own):**

- `unload(cur)` (0x45c9ab): every cart slot tagged `cur` is added with 0x419961 (store add,
  clamped to capacity, so overflow is **destroyed**) and the slot is emptied. The transfer is
  counted in the per-player matrix 0x41c06e.
- `load(cur)` (0x45c7f4):
  1. For the other post o: `short[g] = need_o(g) − count_o[g]` for g in 0..26, kept where > 0.
  2. For each empty cart slot in order: pick the good with the largest `short[g]` (strictly
     greater, so ties go to the lowest good id) that has `takeable_cur(g) > 0`. Remove 1 from the
     current store (0x419990), put it in the slot with tag o, and `short[g] −= 1`.
  - So **the cart is mixed**: up to 10 units over several goods, greedy by shortfall, one unit at
    a time.
  - **The destination's room is not checked.** required can be 255 against a capacity of 100 or
    200, and anything over capacity is destroyed at unload.
  - What is already in other carts is not counted.
  - Goods are moved both ways: every visit unloads what was loaded for this post and loads for
    the other one.
- With no shortfall at the other post (demand and required 0, or already filled) the merchant
  walks back and forth with an empty cart. **Nothing is moved without demand or a required
  amount.**

**Trade mode (either post foreign):**

- `home_exchange` (0x45c6ea):
  1. Unload every slot into the own store. A good is added only if `has_room`; the slot is
     emptied either way.
  2. Load the payment good P into empty slots, only while `takeable > 0` (minimum honoured).
     The count is `empty` slots, or `empty × paid / received` when `paid < received`, so the
     goods received will fit.
  - It succeeds iff the cart then holds at least `paid` units of P.
- `foreign_exchange` (0x45c5aa):
  1. Find a foreign store offer equal to the agreement (6 slots). None → fail.
  2. Repeat while the cart holds at least `paid` units of P and the foreign store has
     `takeable(R) >= received`:
     - deliver `paid` P: added only if `has_room`, slot emptied either way, counted in 0x41c06e;
     - take `received` R into empty slots, decrementing the foreign count.
  3. If the cart fills partway through a batch, the rest of the batch is lost to the merchant.
  - Then return success.
- The required/demand hauling is off in trade mode, even for the own post.

Messages (0x45d01b post, 0x45ce9b clear; 3000 is a duration or cooldown, unit [U]) [V/I]:
- 0x11: post unreachable.
- 0x13: no trade agreement.
- 0x14: payment goods missing at home. The manual note says the payment must be in the home
  warehouse [M 14.4.11.1.2].

### 2.4 Other players [V/M]

- Trading needs the other tribe's store as one post and an agreement copied from one of its
  offers. Store offers are set by script `SetTradeOffer` or, in multiplayer only, from the
  warehouse window [M 14.6.6.7].
- Computer tribes' offers come from scripts (`SetTradeOffer` handler 0x428b8d) [V].
- There is no market place or trading post building:
  - `merchant_house` is `State 2 4` (no storage bit) with no `Inhabitant` and no unlock rule
    [D, `survey/job-data.md`];
  - posts are storage buildings.

## 3. Warehouse window: required, minimum, demand [V/M]

Window mode 7 (0x44f6f2) is the player's own store; mode 8 (0x44faaf) is a foreign one.

- **Capacity line**: text 329 with the capacity from 0x41a419 (good 0) at 0x44f778.
- **Items required** (0x44f7cd..0x44f9a0):
  - the goods with `demand > 0`, sorted descending by demand;
  - at most 5 shown, each as its icon plus `max(1, demand*100/20/20)` = `max(1, demand/4)`
    exclamation marks (1..5).
  - It reads **demand only, not need**: a required amount alone raises no marks.
- **Goods list** (0x449bde..): each good with its count. A red marker (icon 0x8a) appears when
  `minimum > 0`, a green one (0x89) when `required > 0` (0x449c4c, 0x449c7d) [V; M 14.6.6.3].
- **Value fields**: the selected good's minimum (0x44fa05) and required (0x44fa73).
- **Buttons** (dispatcher 0x44b0fd, ids 50000+k, table 0x44b7df). Each sends a command with
  (player, store house, selected good from list 0x449ff9, step):

| Button | Command | Handler | Effect |
|---|---|---|---|
| 50004 | 37 | 0x42cfc8 | required += step |
| 50005 | 38 | 0x42cfdd | required −= step |
| 50006 | 39 | 0x42d00b | minimum += step |
| 50007 | 40 | 0x42d020 | minimum −= step |
| (trade page) | 41 / 42 | 0x42d04e / 0x42d062 | ratio_step(slot, +1 / −1) |
| | 43 / 44 | 0x42d08c / 0x42d0ca | offer[slot] give good / want good (slot < 6, good < 27) |
| | 45 | 0x42d108 | clear offer[slot] |
| 50000 | | 0x44b14b | toggles `[window+0xba]`, [I] stock page / trade page |

- **step = 1, or 10 when bit 0x02 of the input state word `[0x4cf004]+0x18` is set** (0x44b196).
  The same bit means "add to selection" in 0x43bb16, so it is [I] the Shift key.
- Values clamp to 0..255 with no relation to capacity. A minimum above the stock, or a required
  above capacity, is allowed.
- Which button is which on screen (`-`/`+` beside the red and green fields) is [M 14.6.6.4-5];
  their layout positions were not read.

**Demand: raised and lowered [V].**

- **+1 per failed goods search** (0x42605d, tail 0x42651f..0x42655e):
  - When the general goods search 0x453da6 runs with "stores allowed" (its fourth argument 0 →
    flags 0x23) and finds nothing, every own store scanned that held none of the good (up to 10,
    collected by 0x41e9a6) gets `demand[g] += 1`.
  - The signpost-hop repeat (0x453f69) does the same.
  - Callers with stores allowed include the food searches 0x4530fe and 0x453566 (good 2) and
    0x4537c0, 0x458b54, 0x458d06 (good from the task).
  - Carrier collection uses the fourth argument 1 (flags 0x07: stores excluded, 0x453b9c) and
    raises no demand.
  - Which activity each caller is: [I], leads at those addresses.
- **Set to 20** for the payment good at the merchant's own post in trade mode (0x45c545).
- **−1 for every good every 360 ticks (30 s)** (0x419943..0x41995c).

## 4. Who honours required and minimum [V]

- `need` (0x45d784) is called only at 0x45c891/0x45c8a0 (merchant load).
- `takeable` (0x45d7a2) is called only at 0x45c615, 0x45c779 and 0x45c944 (merchant).
- No other code reads the +0x57/+0x72 bytes of a store record. The other matches in the dump
  are other structs; only the window display (0x449c54, 0x449c85, 0x44fa05, 0x44fa73) reads
  them.
- **Carriers, workers, women, contractors and soldiers ignore required and minimum.** The goods
  search tests a store with 0x419ae3, i.e. the raw count (0x41e9a6 → 0x419ae3 → 0x41a24c). They
  only ever look at the own player's houses (0x41c290 = same player).
- A settler taking from a store removes stock with 0x419990, again with no minimum test.
- Demand only drives merchants and the window's marks.

## 5. Storage kinds and capacity [V/D]

- **Stores** are the houses with `State` bit 8 (0x419dff):
  - `stock_tent` (Level 1, capacity 100);
  - `stock_house` and the three headquarters (Level 2, capacity 200);
  - `maya_stock`, `eskimoes_stock`, `indians_stock` (Level 1, capacity 100)
  - [D houses.cif; capacity formula V 0x45d625].
- A store takes goods 0..26 only (0x41a2d9).
- Store adds clamp at capacity (0x41a1b9 store branch). Removal floors at 0.
- `is_full(g)` for a store is `!has_room(g, 1)` (0x419b44).
- Destruction spills the stock as ground piles of up to 5 (0x417d50 → 0x42511b) [V].

### 5.1 Every place the per-good capacity is read (hook points for a shared capacity)

| # | Address | What it does | Reached from |
|---|---|---|---|
| W | 0x45d62f | **writes** `capacity = Level × 100` | store creation 0x45d5c7 ← 0x4192f3 |
| R1 | 0x45d6a6 | `has_room(g, n)`: `count[g] + n <= capacity` | 0x419b7a (`is_full` store branch), 0x45c64e (merchant pays at a foreign store), 0x45c702 (merchant unloads at home in trade mode) |
| R2 | 0x41a1e8 | store add clamps `count[g]` to capacity | 0x41a1b9 ← 0x419961 (add: AddHouseStock 0x428645, deposits 0x45444b, 0x415ef6..0x415f23, 0x43e273, 0x44aab4, 0x45fb39, merchant unload 0x45c9f5) and ← 0x419990 (remove, negative, so no clamp hit) |
| R3 | 0x41a43f | stock info getter returns capacity | display only: 0x44f778 (capacity line), 0x409401, 0x446fe5, 0x449bde, 0x44f062 (count texts) |

Indirect users of R1 through `is_full` 0x419b44:

- for stores: 0x453547, 0x454124 (search dispatcher's 28-entry table), 0x454534, 0x4545b2,
  0x454689, 0x4565d6 (carrier and worker delivery choices);
- for the well, not a store: 0x4198dd.

Raw pool users of `0x4bd870` that do not go through 0x41a4c8 are the create/free and
init/save/clear paths (0x418668, 0x4192ec, 0x41ae5e, 0x41b0fa, 0x41bb2a, 0x45d4a7, 0x45d565)
[V addresses; I purpose]. None of them test capacity.

The merchant's haul-mode load (0x45c7f4) never reads capacity. It overfills and loses the
excess at R2.

## 6. Carriers (summary; ranking still open)

- Storage carriers collect products with stores excluded (flags 0x07) [V 0x453b9c].
- Delivery picks a store that is not `is_full` for the good [V callers above; ranking U, lead
  0x453f8a].
- Carriers neither raise demand by collecting nor read required/minimum (§4).

## 7. Implementation rules

1. **Store policy per store**: `demand, required, minimum: [27]u8`; required/minimum changed by
   ±1 (±10 with Shift), clamped 0..255; demand capped at 20.
2. **Demand**:
   - +1 at every own store a goods search scanned without finding the good, when that search
     may take from stores;
   - set to 20 for the payment good when a trading merchant visits home;
   - −1 for every good every 360 ticks.
3. **Window**: show up to 5 goods by descending demand with `max(1, demand/4)` "!"; a red marker
   when minimum > 0; a green marker when required > 0; the selected good's two values with −/+.
4. **Merchant record**: two posts, a cart of 10 slots each with a good and a destination post,
   a current post index, and an agreement `(recv good, pay good, recv n, pay n)`.
5. **Merchant trip** = walk into the current post's entrance (walk type by cart), then instantly:
   - haul mode (both posts own):
     - unload the slots tagged here (clamped add, excess lost);
     - fill empty slots one by one with the good of largest `need_other − count_other`
       (lowest id on ties) that has `count_here − minimum_here > 0`, tagging the other post;
     - always succeed;
   - trade mode: as in §2.3 (home exchange / foreign exchange, demand 20, messages 0x13/0x14,
     unfriendly post cleared);
   - then experience +JobEducationValue, flip post, next trip. No wait.
6. **Only merchants read required/minimum.** Carriers and consumers use raw counts and their own
   player's houses only.
7. **Shared capacity replacement**: replace R1 (`has_room`), R2 (add clamp) and R3 (display),
   all in one helper, e.g. `store_room(store, g) = min(limit[g] − count[g], total_cap −
   Σcount)`.
   - Decide whether the haul load should respect room. The original does not; respecting it
     removes the silent loss and is the obvious fix to record as a divergence.
   - Note that the player-set per-good limit is a third value, distinct from required (merchant
     target) and minimum (merchant floor).
8. Command ids for replays and multiplayer parity: 23/24 posts, 25 agreement, 37-40
   required/minimum, 41-45 offers.

## 8. Open questions with leads

| Question | Lead |
|---|---|
| Which houses the post picking accepts (stores only? foreign ones only if friendly?) | 0x432524, 0x4328d9..0x432bf2, picking mode 3 |
| Meaning of 0x4128c3/0x412909 at task 5 state 0 | read both |
| Message 0x11/0x13/0x14 texts and the 3000 duration unit | 0x45d01b, message tables |
| Which input bit `[0x4cf004]+0x18` & 2 is (Shift assumed) | writer of the word in the input object (ctor 0x48f1e0) |
| Whether the parent task waits between trips | the T3/T5 push at 0x45ab9d..0x45abb4 |
| Activity per demand-raising caller | 0x4530fe, 0x453566, 0x453631, 0x4537c0, 0x454c39, 0x458b54, 0x458d06 |
| Carrier delivery ranking among stores with room | 0x453f8a, 0x454124 |
| Window button layout for 50004-50016 and the trade page | 0x44f6f2 drawing, `[window+0xba]` |
| Shoe durability for merchants | 0x45bc14 |

## 9. Corrections to earlier docs

- `spec_production.md` §4.2 "on accepting a request he bumps the destination's demand by 20":
  wrong. The bump goes to the merchant's **own** store, for the payment good, only in trade mode
  (0x45c545).
- `spec_production.md` §4.1 "exclamation marks from need(g)": wrong. The marks use demand only
  (0x44f7cd).
- `spec_production.md` §6 `SetTradeOffer` field order: the tokens are
  `<slot> <goodA> <nA> <goodB> <nB>`, stored as `[0]=A [2]=nA [1]=B [3]=nB` (0x428be8..0x428cbd).
  A is what the store gives and B what it wants. Counts are ≤ 8 (0x428c3c, 0x428c8e).
- `docs/GAME_RULES.md` "handcart holds up to 10 units of one good": the cart holds 10 units of
  mixed goods (0x45c910 loop).
