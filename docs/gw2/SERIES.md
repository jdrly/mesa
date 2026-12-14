# My Mesa fork as a patch series

- Fork: jdrly/mesa, branch `gw2-on-mac`.
- Base: athei/mesa `9931d345cf3f3cd0e9f0ff887026526ac9eaebf3`, from Mach9 v0.7.0.
- Series: `series/2026-12-14` for jdrly/gw2-on-mac#505.

I carry two commits on that base, `sparse-record` and this file. I merge the old
`gw2-on-mac` tip (`56d222867d0`) with Git's `ours` strategy to keep published commits
reachable without changing the new tree (workspace ADR 0015). I merge the pull request
without squashing so the workflow can fetch the engine commit from my fork.

## Topics

| Topic | Commits | What I carry | Switch | Evidence and decision |
|---|---|---|---|---|
| `sparse-record` | 1 | My linear texture fix (`29a60e539c0`), fork rules, ADR 0001, workflow and native test | Always on | Metal's `sparseBufferTier` threw on macOS 26. The M1 started with my fix in 0.2.1 (#339). I keep the allocation flag on macOS 27 to avoid querying Metal. |
| `docs` | 1 | This inventory | None | I keep it for replay. |

## Moving to Mach9 v0.7.0

I resolved two conflicts. In `kk_CreateBuffer` I changed only the outer binding test,
keeping the engine's sparse alias tracking and residency tags. In `AGENTS.md` I kept
my fork rules and updated the list of directories I leave alone.

I mark the 44 commits unique to the old history as `previous-base` and skip them.
They include the old Mesa base and my two earlier commits. The replay script ignores
merges. With Mesa's base set to `9931d345cf3`, `gate1 mesa` must reproduce the head
tree both when it builds the series and when it replays it.

## Machine blocks

```series-topics
7b9866a97c1a467aa794e35e08f8df3ece87f24e previous-base
e1c0fdbfd77c6b188f80cc4e2bcfd76a807821e3 previous-base
a86f1cbe89f93f68236b3cbe05960eedc5d7a72e previous-base
441644ace32494cc39cb664d3efbfabe5a4046ff previous-base
b7929292df079652bd5546a333760b3e7f8aef7a previous-base
1c955fd8af8ad02d7cec23c3dfdd08712654ca91 previous-base
912a8e7dbe389c019631d3b3509182d2566794c3 previous-base
7c5e4ef69596f4db564763ed8f51c0ce66c8ad94 previous-base
79220d449a2e9dd6fce39964797164af10248864 previous-base
4540806486c5b6f44ec114c2cf7bd60a412d21ab previous-base
f15a533bb1af138237ec98684066aeb2a93854fa previous-base
c4f0a178a218581c12e5071e7e81f72d5c2a02c2 previous-base
15be2e237e72baa77089c239af4c562b9a84ede7 previous-base
870e8caf7ac60ce4f1eeb241163121a9a90cebe1 previous-base
9957f88b8dc7a9b3193717da0b69838a96de6e9c previous-base
dbc6fe42af040366e033bff7078991264eb22241 previous-base
bd2e85d2251d177a3a405dd2237dc2b50c984f46 previous-base
d54147f0cb14d733af897e954ccc6e8f1ea86b24 previous-base
c804fd37b3bb9225f1e684e9ef7fe323e89a33ea previous-base
d19515d277b299ba8593c1e6f8623b0fc3a6da9a previous-base
e7f7a38e465143bf06c11176c73f18badc7a0693 previous-base
8c4a6a5f9258ea262428e7e1a4eadf772c1d6f4d previous-base
5d99a4f58517b0ba12d1193f989dca619d57e2fe previous-base
65c3369f1c04d394ab4db5c67fb50865eee3fc97 previous-base
670301df703b299e86233f35bb87da5929e4d8eb previous-base
3742594c34b8feb7e047b520bd8e36e4092c512b previous-base
3491d1dee1586fa94de9c4b9c9613292be261ca5 previous-base
4e1ea82d0e8916b000432da0db6b6e54dcdd07c7 previous-base
fbf45d7b3962a138e8d66ed737981bd94ea69f10 previous-base
acba715f2a9b35627d7349284ba2e206ca317118 previous-base
650db7d66b98cb018dc2f3fe7af8b442fa030a36 previous-base
56f1a411aad1c1a7daa201c3c0837ab4fb25a7b7 previous-base
8f50c4d6203a06b66885919ca546861e201a6692 previous-base
e5228efe7a072d3555fbd59416d54c2a11f30b59 previous-base
e1f52fb64872974a6dec8a0f4826671bb5902ece previous-base
d6e1a86fbf118c70382b9dfa9ad9fb4e1b99de80 previous-base
70a6330b2113f78c14b06e3b6d26e1a26ce6e8ab previous-base
6b32d769981ef87c7a523ad9619843dcfd3f8c3a previous-base
9b60e9aba45154461e70646809cec9d596fe38ea previous-base
9c6e908cfdbe79dc1de49fd83b8ead71250d165c previous-base
77c601a1a1dda2e0d7d7109d3f0b4f0ce22e8d45 previous-base
d62ee13d1802dd076267611dbbc09cddece95f9c previous-base
9d08aebd96a01203d1a086fbbbfdf5e5e8db6d75 previous-base
56d222867d05fbb23c120892d8574e32fd2dc1f9 previous-base
29a60e539c0c52c5ed0cfc5c4ce98d3e9d860545 sparse-record
```

```series-rules
docs/gw2/SERIES.md docs
```

```series-order
mode disjoint
sparse-record
docs
```

```series-skip
previous-base
```

```series-titles
sparse-record kk: Linear textures on a buffer take sparseness from my own record, not Metal's sparseBufferTier
docs kk: Record my Mach9 v0.7.0 series
```

## Rules

- A commit needs no line in `series-topics` when the rules place every path it changes. That
  covers the commit that adds this file, and later commits that only touch this file.
- Any other commit gets its line when the series is next rebuilt, and the build refuses one
  without it.
- The series branch is rebuilt under a new date, never rewritten.
- `gw2-on-mac` is never rewritten.
