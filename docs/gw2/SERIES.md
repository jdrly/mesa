# My Mesa fork as a patch series

- Fork: jdrly/mesa, branch `gw2-on-mac`.
- Base: athei/mesa `ec4684d47860553b33891d8fe37675d36ad808d1`, from Mach9 v0.8.1.
- Series: `series/2026-12-21` for jdrly/gw2-on-mac#537.

I carry two commits on that base, `sparse-record` and this file. I merge the old
`gw2-on-mac` tip (`591d217a627`) with Git's `ours` strategy to keep published commits
reachable without changing the new tree (workspace ADR 0015). I merge the pull request
without squashing so the workflow can fetch the engine commit from my fork.

## Topics

| Topic | Commits | What I carry | Switch | Evidence and decision |
|---|---|---|---|---|
| `sparse-record` | 1 | My linear texture fix (`2c9009a7a7a`), fork rules, ADR 0001, workflow and native test | Always on | Metal's `sparseBufferTier` threw on macOS 26. The M1 started with my fix in 0.2.1 (#339). I keep the allocation flag on macOS 27 to avoid querying Metal. |
| `docs` | 1 | This inventory | None | I keep it for replay. |

## Moving to Mach9 v0.8.1

`sparse-record` replayed onto `ec4684d4786` with no conflicts. Mach9 v0.8.1 keeps the
same `bin/build-mesa.sh`, Homebrew formulae, macOS 27.0 floor, and Python requirements
as v0.7.0. I updated `.github/workflows/gw2.yml` with the new base commit, release
version, tarball checksum, and `--strip-components 5` extraction paths for Mach9
v0.8.0+'s `wine.app/Contents/SharedSupport/wine` bundle layout.

I mark the 105 commits unique to the old history as `previous-base` and skip them.
They include the Mach9 v0.7.0 and v0.4.0 bases and my earlier commits. The replay
script ignores merges. With Mesa's base set to `ec4684d4786`, `gate1 mesa` must
reproduce the head tree both when it builds the series and when it replays it.

## Machine blocks

```series-topics
475c36c55893a43db10970fcd3d3292aa5a288f4 previous-base
9881c874bc60e37dd14851669c3bbd0fc00656e7 previous-base
61a126aa383d6811f9d149f979313297d06ddfb4 previous-base
1c639b009c76f0b111f928a07cec44b778c98cf3 previous-base
39e7863fa6b3d4a412ed9498fb284ee6c98f66b2 previous-base
be8af681272faf590e726d8c3184b615e54ac3c7 previous-base
b7d00075b53cf65b663c670d4859ac26042d4f84 previous-base
aa582a2b7d6438ba18c5deb69e292dea97d0f19e previous-base
86b121baa441e89a9d693775976f0ab960f8c1b7 previous-base
248bd1ebb53759c68f2c067ebe5485900e1023d2 previous-base
3ac624eaea9861e77fed2e00833a3dcf8e2cb735 previous-base
254836672ad71164ed5b00af6d3e5142cc151951 previous-base
0370df6e43f04603d9319d45a471bcad48454443 previous-base
b2379bfceda582274d72919371f37245774faf38 previous-base
b9fd73e3e70b0ae76d3220bba068e3fc7296444a previous-base
d8f80d154f0d3c60ce46645c3ed40c6c1c934927 previous-base
933cc8e9615fe141954a2c3e467cad2c7a21a3a9 previous-base
14f0cb5ebf3fc6a6d11dc82658a915ae95bd4058 previous-base
799397bf6512cbebc979067a649cc42ff1d2e99d previous-base
2e93e1785d5254cf5102bf661711d80f4916a6e5 previous-base
7b9dff0a93d489847a8b7e8de0b037bb27ea7e1c previous-base
6a7e2f0e7ab8e9744340b3bb91340dff952c3eb5 previous-base
02d80162b5be235cb83d7dd53354250f7b8833d6 previous-base
fe2f144df60d386f164d8b8f68d5af43b7f23c48 previous-base
25b6d476d25178d85dadfcf0eb3ed8cb23fe98fa previous-base
3ed796eb5fb76f4daf78a5d9a966673add85d07e previous-base
b49cc62a73684e1ac0678e35b18634c76dc52737 previous-base
5908ec9b7553173665269165e68bfceddeb63f7e previous-base
6259429360118ad57b513e35d2f1c2d25ad62dc4 previous-base
2273dfd0053da7e73c923c33f83e087f261522e5 previous-base
1ea51a94f1368fbdecaf76fab28679b6dde31d54 previous-base
3c3a6f1bf22a60409a19820fb9e7a1f8ce639917 previous-base
7cc03402beff793b7d3b1c0274dafa1a55da9ff1 previous-base
e9819f3d25fce035a51e16ac8d6f9376168acbfc previous-base
b5f5a8169b6673783b2d96240831cf93f3d35bd8 previous-base
0d4815ffbecbcff030437ef23edb7a50f0c52196 previous-base
2a7941885ce26629787c4d8163ec248c63c8e0d2 previous-base
d9667b5de7f8893c28d32a5c9832003abd6956c8 previous-base
c32a314e1cf910dcb9441c71d2ad379ec5687150 previous-base
d9babb69967a789263610adb9c92bc405915b5a7 previous-base
5d4fa5fd3be2f5931ce4aadab575707526463dfe previous-base
5da04db0ef5f38e92c10ad6d5b340c26330d6cef previous-base
89cc268ab7606854d0ad9bd069e751154d572d25 previous-base
c4044e5b7694ba479456da34de3cc56a63ca0e1d previous-base
522136fd6855302e824fe62c74bff9d2048a90eb previous-base
b3426c70543430b78c785eba51667a11dde000ae previous-base
9bffafda8545941462a1e3c5d37e008e3b757d18 previous-base
45f552a137207caffddb48d10bb1332d95164015 previous-base
adcb4c147e20b79c527ce9c178bd0f9b9f728645 previous-base
63092e34f44da40faa14ad95f3518f344c2e5861 previous-base
224abe48e9e5a6e3448ddae61aacb6fd69800125 previous-base
d189d69c12288d7873fa50203840eafa6db417b7 previous-base
8f553aded1feb593240822ec2aead2fbcee44220 previous-base
612062a61e13b51a658882603afc88d15a520def previous-base
43992128abaff62a5958baaee2ab36160712b416 previous-base
8fa8e598d0ea41118bb0badfa96baa3090610e75 previous-base
22e958758d921c03b2cfa40b85c2f935199f3750 previous-base
5889069890dae7435d3452fe40814c0b63fc2349 previous-base
9931d345cf3f3cd0e9f0ff887026526ac9eaebf3 previous-base
29a60e539c0c52c5ed0cfc5c4ce98d3e9d860545 previous-base
00c41d3ea30c85778368273a8218508e8fd449c0 previous-base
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
2c9009a7a7a082a3d4078648d4d0e70840673133 sparse-record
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
docs kk: Record my Mach9 v0.8.1 series
```

## Rules

- A commit needs no line in `series-topics` when the rules place every path it changes. That
  covers the commit that adds this file, and later commits that only touch this file.
- Any other commit gets its line when the series is next rebuilt, and the build refuses one
  without it.
- The series branch is rebuilt under a new date, never rewritten.
- `gw2-on-mac` is never rewritten.
