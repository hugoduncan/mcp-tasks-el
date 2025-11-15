;;; mcp-tasks.el --- Emacs interface for mcp-tasks task management -*- lexical-binding: t; -*-

;; Copyright (C) 2025
;; SPDX-License-Identifier: EPL-2.0

;; Author: MCP Tasks Contributors
;; Version: 0.1.0
;; Package-Requires: ((emacs "27.1") (parseedn "1.2.1") (magit-section "4.0"))
;; Keywords: tools, project, tasks
;; URL: https://github.com/hugoduncan/mcp-tasks-el

;; This file is not part of GNU Emacs.

;;; Commentary:

;; MCP Tasks provides an Emacs interface for browsing and editing tasks
;; managed by the mcp-tasks command-line tool.
;;
;; Features:
;; - Browse task hierarchies in a magit-section-based tree view
;; - View stories and their child tasks with visual status indicators
;; - Edit task properties through a widget-based form interface
;; - Create new tasks with proper categorization
;; - Navigate between related tasks
;;
;; Usage:
;;
;; Open the task browser for the current buffer's project:
;;   M-x mcp-tasks
;;
;; The task browser displays:
;; - Two-level hierarchy (stories and their tasks)
;; - Visual indicators for status (open/closed/in-progress/blocked)
;; - Task type indicators (story/task/bug/feature/chore)
;; - Refinement state (unrefined/refined)
;;
;; Key bindings in the task browser:
;; - RET: Open task editor for the task at point
;; - k: Delete task at point
;; - g: Refresh task list
;; - q: Quit browser window
;;
;; Requirements:
;; The mcp-tasks CLI tool must be installed and available in your PATH.
;; Configure the command path with `mcp-tasks-command' if needed.

;;; Code:

(require 'mcp-tasks-custom)
(require 'mcp-tasks-cli)
(require 'mcp-tasks-task-edit)
(require 'mcp-tasks-browser)

;;;###autoload
(defalias 'mcp-tasks #'mcp-tasks-browser-open-for-current-buffer
  "Open the task browser for the current buffer's project.")

(provide 'mcp-tasks)
;;; mcp-tasks.el ends here
