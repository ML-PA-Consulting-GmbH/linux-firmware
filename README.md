# linux-firmware mirror (ML-PA)

Mirror of the official linux-firmware repository,
<https://gitlab.com/kernel-firmware/linux-firmware.git>, used by the Edge OS
kernel build. `git.kernel.org` is a synchronized copy of the same upstream.

| Branch / refs | Content |
|---|---|
| `main` | Upstream `main`, unmodified |
| tags (e.g. `20261019`) | Upstream release tags, unmodified |
| `mirror-sync` (default) | This README and the sync workflow only |

Builds must clone a release tag, never a branch:

```bash
git clone --depth 1 --branch 20261019 https://github.com/ML-PA-Consulting-GmbH/linux-firmware.git
```

## Automatic sync

[`sync-upstream.yml`](.github/workflows/sync-upstream.yml) runs every Monday
(and on demand from the Actions tab). It fetches from GitLab, or from
kernel.org if GitLab is unreachable, and:

- fast-forwards `main`;
- adds new release tags;
- never moves or deletes an existing tag and never force-pushes.

If upstream rewrites `main` or moves a tag that the mirror already has, the run
fails instead of changing the mirror, and GitHub notifies the workflow owner by
email. Such a failure needs a manual review: Edge OS builds pin firmware by tag
and commit.

Only `main` and tags are mirrored; upstream bot branches and merge-request refs
are not.
