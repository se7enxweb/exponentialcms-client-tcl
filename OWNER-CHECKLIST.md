# Owner checklist: distribution of the Tcl package exponentialcms

The release workflow (`.github/workflows/release.yml`) turns every tag `v<version>` into a GitHub release with the
package as `exponentialcms-tcl-<version>.tar.gz` and `.zip` and `SHA256SUMS`. Tcl has no central package registry
that takes uploads: ActiveState's TEApot repository is retired, and tcllib only carries packages maintained in its
own repository. The GitHub release is the distribution, and nothing has to be done for it.

**State (2026-12-16): nothing required.** The step below is an optional listing that makes the package easier to
find. (There is no maintained "awesome Tcl" list on GitHub to add it to; checked 2026-12-16.)

## 1. The Tcler's Wiki (optional)

1. Sign in at <https://wiki.tcl-lang.org> (the wiki asks for a login before an edit).
2. Create the page **exponentialcms** with: one line on what it is ("Tcl client of the Exponential CMS content REST
   API"), the repository <https://github.com/se7enxweb/exponentialcms-client-tcl>, the releases page, the license
   (MIT OR LGPL-2.1-or-later OR GPL-2.0-or-later), and the line `<<categories>> Package | Internet | Web` at the end,
   which lists it under Category Package.

## Afterwards

- A later version is only a tag `v<version>` on `main` (after the version in `exponentialcms/pkgIndex.tcl`,
  `exponentialcms/exponentialcms.tcl`, `exponentialcms/teapot.txt` and `CHANGELOG.md` was raised); the listing above
  points at the repository and needs no change.
