# Search home files

Vela lets a user enter file-search mode from a launcher action row, refine a home-folder search, and open a matching file or folder.

## Sub-features

- `file-search-action` offers a file-search row for a query with at least two characters.
- `file-search-results` lists matching files and folders from the home folder.
- `file-search-refine` updates results as the query changes.
- `file-open` opens a selected file in its default app or a folder in Finder.

## How to get to it (user POV)

- Open the launcher, type at least two characters, and choose `Search for "<query>" on files`.
- Type a file or folder name in file-search mode, then choose a result.

## Driving it with Vela Verify helper

Preconditions:

- The run-specific preview is launched and `"$HELPER" doctor "$RUN_ID"` passes.
- Choose a query that matches a known file in the home folder. `Documents`, `Desktop`, and `Downloads` may require Files and Folders permission.

- **Show the file-search action.** Run `"$HELPER" drive "$RUN_ID" report file-action`. The launcher displays the `Search for "report" on files` action when the query has at least two characters.
- **Enter file-search mode.** Select the file-search action in the launcher and press Return. Confirm the file-search field shows the query and the results list appears. The helper's deeplink-only drive does not submit this action.
- **Open a result.** Select a known result and press Return. Confirm its default app opens, or Finder opens for a folder. Verify the opened path separately.

## Gotchas

- The preview skips the Files-and-Folders prompt, so protected folders may not appear in results.
- File search uses the Spotlight metadata index and may return no result for unindexed files or folders.
- `--ui-test-file` starts directly in file-search mode and is not proof that the user-facing action row works.
- Opening a result is a real side effect. Use a disposable file and verify its path before cleanup.
