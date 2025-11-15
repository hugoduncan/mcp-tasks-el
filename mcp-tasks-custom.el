;;; mcp-tasks-custom.el --- Customization options for mcp-tasks -*- lexical-binding: t; -*-

;; Copyright (C) 2025
;; SPDX-License-Identifier: EPL-2.0

;; This file is part of mcp-tasks.

;;; Commentary:

;; Customization variables for mcp-tasks Emacs package.
;; This file is loaded first to ensure all defcustoms are available
;; to other modules.

;;; Code:

(defgroup mcp-tasks nil
  "Emacs interface for mcp-tasks task management."
  :group 'applications
  :prefix "mcp-tasks-")

(defcustom mcp-tasks-command
  "mcp-tasks"
  "Command to invoke mcp-tasks CLI.
Can be a simple command like \"mcp-tasks\" or a compound command
like \"bb mcp-tasks\". The command will be split on whitespace,
subcommands will be added automatically, and the --format json
flag will be appended automatically."
  :type 'string
  :group 'mcp-tasks)

(defcustom mcp-tasks-query-limit 1000
  "Maximum number of tasks to retrieve in a single query.
This limit is used when refreshing the task browser to prevent
excessive memory usage for projects with large task histories."
  :type 'integer
  :group 'mcp-tasks)

(defcustom mcp-tasks-categories
  '("simple" "medium" "large" "clarify-task")
  "Default task categories for mcp-tasks.
Used as fallback when mcp-tasks CLI is unavailable or does not
support the prompts command. Categories are retrieved dynamically
from the CLI when possible."
  :type '(repeat string)
  :group 'mcp-tasks)

(provide 'mcp-tasks-custom)
;;; mcp-tasks-custom.el ends here
