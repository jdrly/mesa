# 2. Pull requests may use build caches, and pushes never do

Date: 2026-12-24. Issue: jdrly/gw2-on-mac#568.

## Context

A pull request run took about 7 minutes on the macOS runner. Four of them went into work that
gives the same result every time for one `BASE_COMMIT` and one toolchain (run 50881413106): 53 s
for Homebrew's LLVM, 106 s for the stage 1 host tools, and 77 s for the build of the engine's
commit that the object compare holds mine against.

The same workflow publishes the driver my app installs. A stale or wrong cache entry there would
end up on players' Macs, and the object compare only means something when its base is what
`BASE_COMMIT` really builds to.

Until now a push to `gw2-on-mac` skipped that base build and its checks when a green pull request
run had tested the same tree.

## Decision

1. **A push builds everything.** It restores neither cache, builds the stage 1 tools and the
   `BASE_COMMIT` build again, runs every compare and test, and only then publishes. It saves both
   for the pull requests, after the last test. It no longer skips anything because a pull request run was green: that
   run may have used a cache. The one thing a push restores is Mach9's release tarball, which has
   to match its pinned sha256.
2. **A pull request may restore** what a push saved, or what an earlier run of the same pull
   request saved. GitHub keeps a pull request's entries to that pull request, so they reach no
   push and no other pull request.
3. **An entry is named by everything it was made from and with.** `mesa.zsh identity` writes it
   down: macOS, Xcode, its SDK and clang, Python, the Homebrew formulae with their bottle
   rebuilds, `BASE_COMMIT`, this commit's sources around the tools' inputs, and the workflow and
   its scripts. The key is the sha256 of that text. One changed line is a miss.
4. **A restored entry has to prove itself.** It carries its identity and a manifest of its files,
   and `cache.py check` compares both. The tools then compile KosmicKrisp's own shaders, and the
   result has to be byte for byte what it was when they were saved. When any of this fails, the
   run says so and builds. No run saves an entry before all its compares and tests have passed.
5. **What I test is always built in the run.** Every object of the pull request's commit, the
   object compare, the gate against the engine's file and the native test on both bridges run
   each time. The tools are built from `BASE_COMMIT` only, so a commit that changes one of their
   inputs still fails, cached tools or not: the entry carries the list of inputs.

The tools entry also holds the libraries the tools load from Homebrew and clang's headers, under
the same paths, so a run that restores it doesn't install LLVM.

## Considered options

- **Let a push read the caches too.** It would save about 3 minutes on a run nobody waits for,
  and what I publish would depend on an older run.
- **Overwrite one entry per key.** GitHub never overwrites one. Deleting it first needs a token
  that pull request runs would hold too. So each save ends in the run's number, and a restore
  takes the newest entry of that identity.
- **Cache Homebrew's bottles or its whole LLVM.** That is 457 MB packed and 1.9 GB unpacked, for
  a few libraries.
- **Link the tools statically.** Then they need nothing from Homebrew, but they aren't built the
  way Mach9 builds them any more.

## Consequences

- The compare of a pull request can now hold objects from two machines against each other. That
  works because the build is reproducible: the drivers of runs 50881413106 and 50883110590, the
  same tree built on two runners, differ only in the version string, the UUID and the signature.
  If that ever stops, the compare fails on objects the commit didn't touch, or lists them as
  touched through a generated file.
- A push takes longer than it did after a green pull request run, by the base build, the compare
  and the native tests.
- The first pull request run after a new runner image, Homebrew version, `BASE_COMMIT` or change
  to the workflow or its scripts is a miss, and so is one after 7 days without a run, when GitHub
  drops the entry. It takes as long as before.
- A pull request run that fails saves nothing, so the next one builds the tools and the base
  again unless a push has saved them.
- When the tools can't be packed, the run goes on without saving them and shows the failed step.
