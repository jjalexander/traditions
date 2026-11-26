# The spouse search follows the target until it reaches them

**Finding** [O: the user, playing the original]: a settler told to look for a spouse follows the one
they want wherever that one goes, until reaching them. This holds both ways, for a woman looking for
a man and for a man looking for a woman.

**What the static trace said** (`fork_a.md`, Births, task 26):
- The target's stack is reset and they get task 50 Wait_for_time(50) [V].
- The searcher re-paths while the target stays valid and unmarried [V].
- The trace did not say what happens when the target goes into a building [U].

**The engine** (`task_search_partner_update`, `economy_orders.odin`):
- The searcher re-paths whenever the target changes cell.
- When the target is inside a house, the searcher walks to that house's door and waits there. They
  marry once both stand on the same cell after the target comes out.
- The search fails only when:
  - the target dies or marries someone else;
  - a woman's target becomes a soldier (a woman takes no soldier, as in the candidate filter);
  - there is no way to the target.

Waiting at the door is the engine's choice [I]. The user said "wherever he goes", and the
original's behaviour at a building was not observed in detail.

**Before this change** the search failed as soon as the target went inside a building. With the
target's 4.15 s freeze (`spouse_freeze.md`), most searches ended that way.

**Settle by.** Probe the original: order Look for spouse on a woman whose nearest single man works
in a house, and log her path and task while he is inside.
