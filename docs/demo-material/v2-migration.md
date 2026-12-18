# Demo Material v2 Migration Runbook

This runbook moves the published demo material from `demo-material-site/v1`
to `demo-material-site/v2`. It applies once, to the first v2 publication.
Repository maintainers own every step. Each step is a separate, explicit
action. Nothing here runs automatically, and no step deletes published media.

## Why a Migration Step Exists

The v2 pipeline refuses old bundles rather than resetting or emptying the site.
Until a v2 bundle exists:

* The render workflow's full recovery stops on a v1 index, so ordinary
  scheduled runs cannot produce the first v2 bundle.
* The documentation deployment cannot restage v1 material, so docs deployments
  fail with a request to complete this migration.

The `migrate-from-v1` input of the
[Demo Material Render](https://github.com/microsoft/hve-core/blob/main/.github/workflows/demo-material-render.yml)
workflow is the only path across that boundary. The workflow accepts it only
when all of these conditions hold:

* The run is a manual dispatch that names an `author-run-id`.
* The published index is v1.
* No v2 bundle artifact exists.

It starts from an empty v2 site and publishes only when every supported level
(L100, L200, L300, and L400) passes every check. Dispatching it is the
publication authorization: once the bundle passes, the documentation deployment
publishes it and replaces the v1 site.

## 1. Inventory the Current Publication

Fetch `https://microsoft.github.io/hve-core/demo-material/index.json` and record
its `schema_version`, levels, and file list in the migration issue or PR.

| Published schema        | Action                                                                                                                                    |
|-------------------------|-------------------------------------------------------------------------------------------------------------------------------------------|
| `demo-material-site/v1` | Continue with this runbook.                                                                                                               |
| `demo-material-site/v2` | Stop because migration already completed. Use the normal authoring and render pipeline.                                                   |
| No index (HTTP 404)     | Stop because nothing is published yet. Dispatch a normal render with an `author-run-id` and no migration input to start an empty v2 site. |

## 2. Archive the v1 Bundle

Keep a complete copy of the v1 material outside GitHub Pages before anything
replaces it. Use the v1 recovery tool from the last commit before the v2 change
merged. It downloads every file the v1 index lists and verifies its hash:

```bash
V1_COMMIT="<parent commit of the v2 merge on main>"
git show "${V1_COMMIT}:.github/skills/experimental/hve-demo-material/scripts/artifact_lookup.py" \
  > ./artifact_lookup_v1.py
python3 ./artifact_lookup_v1.py recover \
  --site-url https://microsoft.github.io/hve-core/ --target demo-material-v1-archive
```

Store `demo-material-v1-archive` where maintainers can retrieve it later, for
example as an asset on a draft release. Record its storage location in the
migration issue. Do not continue until the archive is complete.

## 3. Choose the Author Run

Pick a successful default-branch
[Demo Material Author](https://github.com/microsoft/hve-core/blob/main/.github/workflows/demo-material-author.md)
run whose `demo-material-content-v2-<run id>` artifact has not expired and
covers L100, L200, L300, and L400. Review its authored slide content. If no
matching run exists or source files did not change since the last build,
dispatch the author workflow manually with `levels` set to `L100 L200 L300 L400`
and `force` enabled, then wait for it to succeed.

## 4. Dispatch the Migration Render

Run the render workflow manually with `author-run-id` set to the chosen run and
`migrate-from-v1` checked. The run:

* Fails immediately if the conditions above do not hold.
* Renders each level and skips v1 recovery.
* Assembles with `--require-levels L100 L200 L300 L400`, so a missing or
  failing level stops the run before any bundle is uploaded.
* Uploads `demo-material-site-v2-<run id>` and dispatches the documentation
  deployment.

## 5. Verify Provenance and Publication

1. Confirm that the render run ran on the default branch, its `Assemble the
   bundle` step logged no `WARNING` lines, and the uploaded artifact name
   matches the run ID.
2. Download the artifact and run
   `python3 plugins/planning/skills/presentation-media-production/scripts/demo-material/scripts/artifact_lookup.py validate-site --target <download>`.
3. Confirm that the deployment run's `source-run-id` is the render run, and
   that the published `index.json` reports `demo-material-site/v2` with
   L100, L200, L300, and L400.
4. Open the [Demo Material](./) page and play one video, open one deck, and
   read one transcript per level.

## Ongoing Regeneration, Retries, and Forced Builds

Once the site runs on `demo-material-site/v2`, routine updates and recovery use
the standard workflows without `migrate-from-v1`:

* Scheduled retries: `Demo Material Render` runs daily to pick up the oldest
  unrecorded successful author run and runs a weekly retry pass after Monday's
  pickup (`cron: '47 5 * * 1'`) to trigger authoring again for any level whose
  latest attempt failed or has not yet produced a passing bundle.
* Forced authoring builds: dispatch `Demo Material Author` manually with
  `force: true` (and an optional space-separated `levels` list such as
  `L100 L300`) to re-author levels even when their pinned source files have not
  changed.
* Manual render replay or bundle refresh: dispatch `Demo Material Render`
  manually with `author-run-id` to render a specific successful author run, or
  leave `author-run-id` empty to refresh the latest passing v2 bundle before
  GitHub Actions artifact expiry (automatic refresh runs after 60 days against
  90-day retention).

## Rollback Criteria

| Scenario                 | Action                                                                                                                                                                           |
|--------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Failure before upload    | A failed guard, render, or required-level check uploads nothing, and GitHub Pages keeps serving v1. Fix the cause and repeat from step 3.                                        |
| Defect after publication | Prefer a forward fix. Dispatch a forced author run (`force: true`) if sources are unchanged, then render the new `author-run-id`. Passing levels stay intact during recovery.    |
| Restore v1               | Manual maintainer action not automated by the pipeline. Revert the v2 change on `main`, deploy the site with the archived v1 bundle under `demo-material/`, and record approval. |

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
