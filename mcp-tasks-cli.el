;;; mcp-tasks-cli.el --- CLI wrapper for mcp-tasks commands -*- lexical-binding: t; -*-

;; Copyright (C) 2025
;; SPDX-License-Identifier: EPL-2.0

;;; Commentary:

;; Provides Emacs Lisp wrapper functions for invoking mcp-tasks CLI commands.
;; Handles command execution, argument building, JSON/EDN parsing, and error handling.
;;
;; Main entry points:
;; - `mcp-tasks-cli-select-tasks': Query tasks with optional filters
;; - `mcp-tasks-cli-update-task': Update task fields
;; - `mcp-tasks-cli-add-task': Create new tasks

;;; Code:

(require 'mcp-tasks-custom)
(require 'parseedn)

;;; EDN to hash table conversion

(defun mcp-tasks-cli--edn-to-hash (data)
  "Convert EDN DATA structure to hash tables with string keys.
parseedn returns hash tables with keyword keys - convert them to string keys.
Recursively processes nested structures."
  (cond
   ;; Hash table with keyword keys -> hash table with string keys
   ((hash-table-p data)
    (let ((ht (make-hash-table :test 'equal)))
      (maphash (lambda (key value)
                 (let ((string-key (if (keywordp key)
                                       (substring (symbol-name key) 1)
                                     (format "%s" key))))
                   (puthash string-key
                            (mcp-tasks-cli--edn-to-hash value)
                            ht)))
               data)
      ht))
   ;; Vector -> list
   ((vectorp data)
    (mapcar #'mcp-tasks-cli--edn-to-hash (append data nil)))
   ;; List -> list (recursively process elements)
   ((listp data)
    (mapcar #'mcp-tasks-cli--edn-to-hash data))
   ;; Primitives (strings, numbers, booleans, nil, keywords)
   (t data)))

;;; Error handling helpers

(defun mcp-tasks-cli--categorize-error (stderr _exit-code)
  "Categorize error based on STDERR content and EXIT-CODE.
Returns a symbol indicating the error category:
  \\='not-found         - mcp-tasks directory not found
  \\='executable-missing - CLI executable not found
  \\='task-not-found    - Referenced task does not exist
  \\='parent-not-found  - Referenced parent task does not exist
  \\='category-invalid  - Referenced category is invalid
  \\='permission-denied - Permission error accessing files
  \\='parse-error       - Error parsing task files
  \\='unknown           - Unrecognized error"
  (cond
   ((string-match-p "No .mcp-tasks directory found\\|tasks directory not found" stderr)
    'not-found)
   ((string-match-p "task.*not found\\|Task with id.*does not exist" stderr)
    'task-not-found)
   ((string-match-p "parent.*not found\\|Parent task.*does not exist\\|invalid parent" stderr)
    'parent-not-found)
   ((string-match-p "category.*not found\\|Invalid category\\|unknown category" stderr)
    'category-invalid)
   ((string-match-p "permission denied\\|Permission denied\\|access denied" stderr)
    'permission-denied)
   ((string-match-p "parse error\\|invalid.*syntax\\|malformed\\|unexpected.*token" stderr)
    'parse-error)
   (t 'unknown)))

(defun mcp-tasks-cli--suggest-resolution (error-category _stderr)
  "Provide resolution suggestion based on ERROR-CATEGORY and STDERR.
Returns a string with actionable advice for the user."
  (pcase error-category
    ('not-found
     "Initialize mcp-tasks in your project: run 'mcp-tasks init' in the project root")
    ('executable-missing
     (format "Install mcp-tasks CLI: https://github.com/your-repo/mcp-tasks\nSearched for: %s"
             mcp-tasks-command))
    ('task-not-found
     "Verify the task ID exists: run 'mcp-tasks list' to see available tasks")
    ('parent-not-found
     "The specified parent task does not exist. Check the parent task ID")
    ('category-invalid
     "Check available categories: run 'mcp-tasks prompts list' to see valid categories")
    ('permission-denied
     "Check file permissions in .mcp-tasks/ directory")
    ('parse-error
     "Task files may be corrupted. Check .mcp-tasks/tasks.ednl for syntax errors")
    ('unknown
     (format "Review the error details above. Run the command manually to investigate:\n  cd <project-root> && %s <subcommand>"
             mcp-tasks-command))))

;;; Base CLI invocation

(defun mcp-tasks-cli--call (project-root subcommand args)
  "Invoke mcp-tasks CLI with SUBCOMMAND and ARGS in PROJECT-ROOT.
Returns a cons cell (SUCCESS . DATA) where:
- SUCCESS is t on successful execution, nil on error
- DATA is the parsed EDN structure on success, or error message string on failure

SUBCOMMAND is a string like \"select-tasks\" or \"update-task\".
ARGS is a list of argument strings to pass to the CLI."
  (if (not (and project-root
                (file-directory-p project-root)))
      (cons nil "Invalid project root directory")
    (let* ((command-parts (split-string mcp-tasks-command))
           (program (car command-parts))
           (base-args (cdr command-parts)))
      (if (not (executable-find program))
          (let ((error-msg (format "mcp-tasks executable not found: %s" program))
                (suggestion (mcp-tasks-cli--suggest-resolution 'executable-missing "")))
            (message "mcp-tasks CLI error: %s\n%s" error-msg suggestion)
            (cons nil (format "%s\n\n%s" error-msg suggestion)))
        (let* ((default-directory project-root)
               (output-buffer (generate-new-buffer " *mcp-tasks-output*"))
               (error-file (make-temp-file "mcp-tasks-error-"))
               (full-args (append base-args
                                  (list subcommand)
                                  args
                                  '("--format" "edn")))
               (full-command (mapconcat #'shell-quote-argument
                                        (cons program full-args)
                                        " ")))
          ;; Log CLI invocation to *Messages* for debugging
          (message "mcp-tasks CLI: %s (in %s)" full-command project-root)
          (unwind-protect
              (condition-case cli-err
                  (let ((exit-code (apply #'call-process
                                          (append (list program nil
                                                        (list output-buffer error-file)
                                                        nil)
                                                  full-args))))
                    (if (= 0 exit-code)
                        (with-current-buffer output-buffer
                          (goto-char (point-min))
                          (if (> (buffer-size) 0)
                              (let* ((edn-data (parseedn-read))
                                     (data (if (listp edn-data) (car edn-data) edn-data)))
                                (cons t (mcp-tasks-cli--edn-to-hash data)))
                            (cons t nil)))
                      (let* ((stderr (with-temp-buffer
                                       (insert-file-contents error-file)
                                       (string-trim (buffer-string))))
                             (error-category (mcp-tasks-cli--categorize-error stderr exit-code))
                             (suggestion (mcp-tasks-cli--suggest-resolution error-category stderr))
                             (error-msg (format "mcp-tasks %s failed (exit %d):\n%s"
                                                subcommand exit-code stderr)))
                        (message "mcp-tasks CLI error: %s\n\nSuggestion: %s" error-msg suggestion)
                        (cons nil (format "%s\n\nSuggestion: %s" error-msg suggestion)))))
                (error
                 (let ((error-msg (format "Error calling mcp-tasks %s: %s"
                                          subcommand (error-message-string cli-err))))
                   (message "mcp-tasks CLI error: %s" error-msg)
                   (cons nil error-msg))))
            (kill-buffer output-buffer)
            (when (file-exists-p error-file)
              (delete-file error-file))))))))

;;; Task query functions

(defun mcp-tasks-cli-select-tasks (project-root &optional filters)
  "Query tasks using mcp-tasks select-tasks command in PROJECT-ROOT.
FILTERS is a plist with optional keys:
  :task-id      - Filter by specific task ID (integer)
  :parent-id    - Filter by parent task ID (integer)
  :status       - Filter by status
                  (string: \"open\", \"closed\", \"in-progress\", \"blocked\")
  :type         - Filter by type
                  (string: \"task\", \"bug\", \"feature\", \"story\", \"chore\")
  :blocked      - Filter by blocked status (boolean)
  :limit        - Maximum number of tasks to return (integer)
  :unique       - Enforce 0 or 1 task matches (boolean)
  :title-pattern - Pattern to match task titles (string)

Returns a cons cell (SUCCESS . DATA) where:
- SUCCESS is t on successful execution, nil on error
- DATA is the parsed EDN response hash table on success, or error message on failure
The response typically has keys: \"tasks\" (list) and \"metadata\" (hash)."
  (if (not project-root)
      (cons nil "No project root provided")
    (let ((args '()))
      ;; Build argument list from filters
      (when-let ((task-id (plist-get filters :task-id)))
        (push "--task-id" args)
        (push (number-to-string task-id) args))
      (when-let ((parent-id (plist-get filters :parent-id)))
        (push "--parent-id" args)
        (push (number-to-string parent-id) args))
      (when-let ((status (plist-get filters :status)))
        (push "--status" args)
        (push status args))
      (when-let ((type (plist-get filters :type)))
        (push "--type" args)
        (push type args))
      (when-let ((blocked (plist-member filters :blocked)))
        (push "--blocked" args)
        (push (if (plist-get filters :blocked) "true" "false") args))
      (when-let ((limit (plist-get filters :limit)))
        (push "--limit" args)
        (push (number-to-string limit) args))
      (when (plist-get filters :unique)
        (push "--unique" args)
        (push "true" args))
      (when-let ((title-pattern (plist-get filters :title-pattern)))
        (push "--title-pattern" args)
        (push title-pattern args))
      ;; Call CLI with built arguments (reverse because we pushed in reverse order)
      (mcp-tasks-cli--call project-root "list" (nreverse args)))))

(defun mcp-tasks-cli-update-task (project-root task-id updates)
  "Update task TASK-ID in PROJECT-ROOT using property list.

Supported keys in the UPDATES plist:
  :title         - New task title (string)
  :description   - New description (string)
  :design        - New design notes (string)
  :status        - New status
                   (string: \"open\", \"closed\", \"in-progress\", \"blocked\")
  :type          - New type (string: \"task\", \"bug\", \"feature\",
                   \"story\", \"chore\")
  :category      - New category (string)
  :parent-id     - New parent task ID (integer, nil to remove)
  :meta          - New metadata hash table
                   (encoded as JSON, use nil to clear)
  :relations     - New relations list
                   (encoded as JSON, use nil to clear)

Returns a cons cell (SUCCESS . DATA) where:
- SUCCESS is t on successful execution, nil on error
- DATA is the parsed EDN response hash table on success, or error message on failure."
  (if (not (and project-root task-id))
      (cons nil "Project root and task ID required")
    (let ((args (list "--task-id" (number-to-string task-id))))
      ;; Build argument list from updates
      (when-let ((title (plist-get updates :title)))
        (setq args (append args (list "--title" title))))
      (when-let ((description (plist-get updates :description)))
        (setq args (append args (list "--description" description))))
      (when-let ((design (plist-get updates :design)))
        (setq args (append args (list "--design" design))))
      (when-let ((status (plist-get updates :status)))
        (setq args (append args (list "--status" status))))
      (when-let ((type (plist-get updates :type)))
        (setq args (append args (list "--type" type))))
      (when-let ((category (plist-get updates :category)))
        (setq args (append args (list "--category" category))))
      (when (plist-member updates :parent-id)
        (let ((parent-id (plist-get updates :parent-id)))
          (setq args (append args (list "--parent-id"
                                       (if parent-id (number-to-string parent-id) "null"))))))
      ;; Complex fields encoded as JSON
      (when (plist-member updates :meta)
        (let ((meta (plist-get updates :meta)))
          (setq args (append args (list "--meta" (json-encode meta))))))
      (when (plist-member updates :relations)
        (let ((relations (plist-get updates :relations)))
          (setq args (append args (list "--relations" (json-encode relations))))))
      ;; Call CLI with built arguments
      (mcp-tasks-cli--call project-root "update" args))))

(defun mcp-tasks-cli-add-task (project-root title category &optional options)
  "Create new task with TITLE and CATEGORY in PROJECT-ROOT.
OPTIONS is a plist with optional keys:
  :description - Task description (string)
  :design      - Design notes (string)
  :type        - Task type (string: \"task\", \"bug\", \"feature\",
                 \"story\", \"chore\")
  :parent-id   - Parent task ID (integer)
  :prepend     - If true, add task at beginning (boolean)

Returns a cons cell (SUCCESS . DATA) where:
- SUCCESS is t on successful execution, nil on error
- DATA is the parsed EDN response hash table on success, or error message on failure."
  (if (not (and project-root title category))
      (cons nil "Project root, title, and category required")
    (let ((args (list "--title" title
                      "--category" category)))
      ;; Build argument list from options
      (when-let ((description (plist-get options :description)))
        (setq args (append args (list "--description" description))))
      (when-let ((design (plist-get options :design)))
        (setq args (append args (list "--design" design))))
      (when-let ((type (plist-get options :type)))
        (setq args (append args (list "--type" type))))
      (when-let ((parent-id (plist-get options :parent-id)))
        (setq args (append args (list "--parent-id" (number-to-string parent-id)))))
      (when (plist-get options :prepend)
        (setq args (append args (list "--prepend" "true"))))
      ;; Call CLI with built arguments
      (mcp-tasks-cli--call project-root "add" args))))

(defun mcp-tasks-cli-list-prompts (project-root)
  "List the available prompt templates from mcp-tasks in PROJECT-ROOT.
Returns a cons cell (SUCCESS . DATA) where:
- SUCCESS is t on successful execution, nil on error
- DATA is the parsed EDN response hash table on success, or error message on failure
Response keys: \"prompts\" (a list of prompt objects) and \"metadata\" (hash)."
  (if (not project-root)
      (cons nil "No project root provided")
    (mcp-tasks-cli--call project-root "prompts" '("list"))))

(defun mcp-tasks-cli-get-categories (project-root)
  "Get list of available task categories from mcp-tasks CLI in PROJECT-ROOT.
Returns a list of category name strings on success, or nil on error.
Categories are extracted from the prompts list returned by the CLI."
  (let ((result (mcp-tasks-cli-list-prompts project-root)))
    (when (car result)
      (let* ((data (cdr result))
             (prompts (gethash "prompts" data))
             (categories '()))
        ;; Extract category names from prompts
        ;; Categories are prompts with names matching known category patterns
        (dolist (prompt prompts)
          (let ((name (gethash "name" prompt)))
            ;; Include prompts that are likely categories
            ;; (simple, medium, large, clarify-task, etc.)
            (when (member name '("simple" "medium" "large" "clarify-task"))
              (push name categories))))
        (nreverse categories)))))

(provide 'mcp-tasks-cli)
;;; mcp-tasks-cli.el ends here
