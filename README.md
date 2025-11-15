# mcp-tasks.el

Emacs interface for browsing and editing tasks managed by the [mcp-tasks](https://github.com/hugoduncan/mcp-tasks) command-line tool.

## Features

- **Task Browser**: Visual task hierarchy using magit-section-based tree view
- **Task Editor**: Widget-based form interface for editing task properties
- **Status Indicators**: Clear visual indicators for task status (open/closed/in-progress/blocked)
- **Task Types**: Support for stories, tasks, bugs, features, and chores
- **Refinement Tracking**: Visual indicators for task refinement state
- **Standalone Usage**: Works independently or as part of AI Dashboard

## Requirements

- Emacs 27.1 or later
- [mcp-tasks CLI tool](https://github.com/hugoduncan/mcp-tasks) installed and available in PATH
- Dependencies (installed automatically):
  - `parseedn` (version 1.2.1+)
  - `magit-section` (version 4.0+)

## Installation

### Using package.el

1. Clone the repository or download the package
2. Add the package directory to your `load-path`:

```elisp
(add-to-list 'load-path "/path/to/emacs-mcp-tasks-el")
(require 'mcp-tasks)
```

### Using use-package

```elisp
(use-package mcp-tasks
  :load-path "/path/to/emacs-mcp-tasks-el"
  :commands (mcp-tasks)
  :custom
  (mcp-tasks-command "mcp-tasks")  ; or "bb mcp-tasks" if using Babashka
  (mcp-tasks-query-limit 1000))
```

### Manual Installation

1. Ensure dependencies are installed:
   - `parseedn`: Available on MELPA
   - `magit-section`: Available on MELPA

2. Add the package to your Emacs configuration:

```elisp
(add-to-list 'load-path "/path/to/emacs-mcp-tasks-el")
(require 'mcp-tasks)
```

## Usage

### Opening the Task Browser

From any buffer in a project with mcp-tasks:

```
M-x mcp-tasks
```

This opens a task browser showing the task hierarchy for the current project. The browser automatically detects the project root using `project.el` or `projectile`.

### Task Browser Interface

The task browser displays a two-level hierarchy:

```
Story Title [status] [refinement-state]
  ├─ Task 1 [status] [type]
  ├─ Task 2 [status] [type]
  └─ Task 3 [status] [type]
```

**Status Indicators:**
- `[open]` - Task not started
- `[in-progress]` - Currently being worked on
- `[blocked]` - Blocked by dependencies
- `[closed]` - Completed

**Type Indicators:**
- `[story]` - Epic or story containing child tasks
- `[task]` - Standard task
- `[bug]` - Bug fix
- `[feature]` - New feature
- `[chore]` - Maintenance work

**Refinement State:**
- `[unrefined]` - Needs design/breakdown
- `[refined]` - Has design, ready for work
- `[with-children]` - Story with child tasks

### Key Bindings

| Key | Action |
|-----|--------|
| `RET` | Open task editor for task at point |
| `k` | Delete task at point |
| `g` | Refresh task list from mcp-tasks CLI |
| `q` | Quit browser window |
| `TAB` | Toggle section visibility |
| `n` | Next task |
| `p` | Previous task |

### Task Editor

Press `RET` on any task to open the task editor. The editor provides a form interface for modifying task properties:

- **Title**: Task title
- **Description**: Detailed task description
- **Category**: Task category (workflow specification)
- **Status**: Current status (open/in-progress/blocked/closed)
- **Type**: Task type (story/task/bug/feature/chore)
- **Design**: Design notes and implementation plan
- **Parent ID**: Parent task ID (for subtasks)

**Editor Buttons:**
- `[Save]` - Save changes and close editor
- `[Cancel]` - Close editor without saving

## Customization

### Command Configuration

If the `mcp-tasks` CLI is not in your PATH, or you use a wrapper like Babashka:

```elisp
(setq mcp-tasks-command "bb mcp-tasks")
```

### Query Limit

Control the maximum number of tasks retrieved in a single query:

```elisp
(setq mcp-tasks-query-limit 1000)  ; Default: 1000
```

Adjust this lower for large projects to improve performance, or higher if you need to see more historical tasks.

### Customization Group

All options are available via the customization interface:

```
M-x customize-group RET mcp-tasks RET
```

## Example Workflow

1. **Open Browser**: `M-x mcp-tasks` from any project file
2. **Navigate**: Use `n`/`p` or arrow keys to browse tasks
3. **View Details**: Press `RET` on a task to open the editor
4. **Edit Task**: Modify fields in the editor form
5. **Save Changes**: Click `[Save]` or press `C-c C-c`
6. **Refresh**: Press `g` to reload tasks from CLI

## Standalone vs AI Dashboard Integration

This package can be used in two ways:

### Standalone Mode

Use `mcp-tasks` independently to browse and edit tasks in any project:

```elisp
(require 'mcp-tasks)
```

### AI Dashboard Integration

When used with [AI Dashboard](https://github.com/hugoduncan/ai-dashboard), task browsing is integrated into the dashboard interface. AI Dashboard adds:

- Real-time task tracking from Claude Code sessions
- Project-level task aggregation
- Active task highlighting
- Automatic cache invalidation

## Project Structure

```
emacs-mcp-tasks-el/
├── mcp-tasks.el           # Main entry point with autoload
├── mcp-tasks-custom.el    # Customization variables
├── mcp-tasks-cli.el       # CLI wrapper and JSON/EDN parsing
├── mcp-tasks-browser.el   # Task tree browser using magit-section
├── mcp-tasks-task-edit.el # Task editing interface with widgets
├── test/                  # Test suite
│   ├── test-mcp-tasks-cli.el
│   ├── test-mcp-tasks-browser.el
│   └── test-mcp-tasks-task-edit.el
├── Makefile              # Build and test automation
└── README.md             # This file
```

## Development

### Running Tests

```bash
make test         # Run all tests with verbose output
make test-quiet   # Run tests showing only failures
make compile      # Byte-compile all source files
make lint         # Run checkdoc linter
make check        # Compile and test
```

### Running Specific Tests

```bash
make test-one TEST=test-name
make test-one TEST='"test-pattern-*"'
```

## Troubleshooting

### "mcp-tasks command not found"

Ensure the `mcp-tasks` CLI is installed and in your PATH. Test from terminal:

```bash
mcp-tasks list --format json
```

If using Babashka, configure the command:

```elisp
(setq mcp-tasks-command "bb mcp-tasks")
```

### Verifying mcp-tasks Installation

Check which command Emacs is using:

```elisp
M-: mcp-tasks-command RET
```

Verify installation and version:

```bash
mcp-tasks --version
```

Confirm the command works with JSON output:

```bash
mcp-tasks list --format json --limit 1
```

### "Project root not found"

The package uses `project.el` or `projectile` to detect project roots. Ensure your project is:
- A git repository, or
- Contains a `.project` file, or
- Is configured in `project-list-file` or `projectile-known-projects`

### Permission Errors

If you see "Permission denied" errors related to `.mcp-tasks/` directory:

```bash
# Check permissions
ls -ld .mcp-tasks

# Fix if needed (adjust permissions as appropriate)
chmod 755 .mcp-tasks
chmod 644 .mcp-tasks/*.ednl
```

Common causes:
- Files created by different user
- Incorrect umask settings
- Network filesystem permission issues

### Performance Tuning for Large Projects

For projects with many tasks, adjust the query limit to improve performance:

```elisp
;; Default is 100, reduce for faster initial display
(setq mcp-tasks-query-limit 50)

;; Or increase to see more tasks at once
(setq mcp-tasks-query-limit 200)
```

Note: The browser loads tasks incrementally, so a lower limit improves initial rendering.

### Debugging CLI Invocation

All CLI invocations are logged to the `*Messages*` buffer (since Task 288):

```elisp
M-x view-echo-area-messages RET
```

Look for lines starting with "mcp-tasks-cli:" showing the exact command and arguments used.

For detailed debugging, evaluate:

```elisp
;; Check what command would be executed
(mcp-tasks-cli--build-command "list" '(("format" . "json")))

;; Manually invoke CLI to see raw output
(mcp-tasks-cli--invoke "list" '(("format" . "json") ("limit" . "5")))
```

### Tasks not updating

Press `g` in the task browser to refresh from the mcp-tasks CLI. The browser does not auto-refresh.

## License

Copyright (C) 2025 MCP Tasks Contributors

This program and the accompanying materials are made available under the
terms of the Eclipse Public License 2.0 which is available at
https://www.eclipse.org/legal/epl-2.0/

SPDX-License-Identifier: EPL-2.0

## Contributing

[Contribution guidelines to be determined]

## Related Projects

- [mcp-tasks](https://github.com/hugoduncan/mcp-tasks) - Task management CLI
- [AI Dashboard](https://github.com/hugoduncan/ai-dashboard) - Real-time monitoring for AI agents
