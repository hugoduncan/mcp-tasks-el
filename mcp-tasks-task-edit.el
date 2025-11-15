;;; mcp-tasks-task-edit.el --- Single task editor for mcp-tasks -*- lexical-binding: t; -*-

;; Copyright (C) 2025
;; SPDX-License-Identifier: EPL-2.0

;;; Commentary:

;; Provides a form-based editor for viewing and modifying individual
;; tasks. Uses editable fields for task properties with save/cancel
;; operations via mcp-tasks CLI.

;;; Code:

(require 'mcp-tasks-cli)
(require 'widget)
(require 'wid-edit)

(declare-function mcp-tasks-cli-list-prompts "mcp-tasks-cli")

;;; Buffer-local variables

(defvar-local mcp-tasks-task-edit--project-root nil
  "The project root directory path for this task editor.")

(defvar-local mcp-tasks-task-edit--project-name nil
  "The project name for display purposes.")

(defvar-local mcp-tasks-task-edit--task-id nil
  "The task ID being edited in this buffer.")

(defvar-local mcp-tasks-task-edit--original-data nil
  "The original task data for detecting changes.")

(defvar-local mcp-tasks-task-edit--widgets nil
  "Alist mapping field names to widget objects.
Keys are strings like \"title\", \"type\", \"status\".")

(defvar-local mcp-tasks-task-edit--category-options nil
  "Cached list of available category names for this task editor.
Fetched from mcp-tasks prompts list on first use.")

;;; Constants

(defconst mcp-tasks-task-edit--type-options
  '("story" "task" "bug" "feature" "chore")
  "Valid values for task type field.")

(defconst mcp-tasks-task-edit--status-options
  '("open" "in-progress" "closed" "blocked")
  "Valid values for task status field.")

;;; Mode definition

(defvar mcp-tasks-task-edit-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map widget-keymap)
    (define-key map (kbd "C-c C-c") #'mcp-tasks-task-edit-save)
    (define-key map (kbd "C-c C-k") #'mcp-tasks-task-edit-cancel)
    (define-key map (kbd "C-c g") #'mcp-tasks-task-edit-refresh)
    (define-key map (kbd "q") #'mcp-tasks-task-edit-cancel)
    map)
  "Keymap for `mcp-tasks-task-edit-mode'.
Inherits from `widget-keymap' for TAB/S-TAB navigation.")

(define-derived-mode mcp-tasks-task-edit-mode nil "MCP Task Edit"
  "Major mode for editing individual tasks in mcp-tasks.

Key bindings:
\\{mcp-tasks-task-edit-mode-map}"
  :group 'mcp-tasks
  (setq-local revert-buffer-function #'mcp-tasks-task-edit--revert-buffer))

;;; Category options management

(defun mcp-tasks-task-edit--get-category-options ()
  "Get list of available category names from mcp-tasks.
Returns cached value if available, otherwise fetches from CLI and caches.
Falls back to default categories if CLI call fails or project root not set.

Returns a list of strings representing available category names."
  (or mcp-tasks-task-edit--category-options
      (let ((fetched-categories
             (when mcp-tasks-task-edit--project-root
               (let* ((cli-result (mcp-tasks-cli-list-prompts
                                   mcp-tasks-task-edit--project-root))
                      (success (car cli-result))
                      (data (cdr cli-result))
                      (prompts (when success (gethash "prompts" data))))
                 (when prompts
                   (mapcar (lambda (prompt)
                            (gethash "name" prompt))
                          (seq-filter (lambda (prompt)
                                       (string= "category"
                                               (gethash "type" prompt)))
                                     prompts)))))))
        (setq mcp-tasks-task-edit--category-options
              (or fetched-categories '("simple" "medium" "large")))
        mcp-tasks-task-edit--category-options)))

;;; Form Rendering

(defun mcp-tasks-task-edit--get-field-value (task field-name &optional default)
  "Get FIELD-NAME value from TASK hash table, or DEFAULT if not found.
Returns the field value as a string, or empty string if not found
and no DEFAULT provided."
  (or (gethash field-name task) default ""))

(defun mcp-tasks-task-edit--render-field (label field-name value &optional readonly)
  "Render a single-line field with LABEL, FIELD-NAME, and VALUE.
If READONLY is non-nil, render as plain text. Otherwise create an
editable-field widget and store it in `mcp-tasks-task-edit--widgets'
for later value extraction.

Returns nil. Side effect: inserts text into buffer and may add widget to
`mcp-tasks-task-edit--widgets'."
  (if readonly
      ;; Read-only: just insert text
      (progn
        (widget-insert (propertize (format "%s: " label) 'face 'bold))
        (widget-insert (format "%s\n" (or value ""))))
    ;; Editable: create widget
    (progn
      (widget-insert (propertize (format "%s: " label) 'face 'bold))
      (let ((widget (widget-create 'editable-field
                                   :size 60
                                   :format "%v"
                                   :value (or value "")
                                   :validate (lambda (widget)
                                               (let ((value (widget-value widget)))
                                                 (if (string-empty-p (string-trim value))
                                                     widget
                                                   nil))))))
        (push (cons field-name widget) mcp-tasks-task-edit--widgets)
        (widget-insert "\n")))))

(defun mcp-tasks-task-edit--render-textarea (label field-name value &optional readonly)
  "Render a multi-line textarea with LABEL, FIELD-NAME, and VALUE.
If READONLY is non-nil, render as plain text. Otherwise create a text widget
and store it in `mcp-tasks-task-edit--widgets' for later value extraction.

Returns nil. Side effect: inserts text into buffer and may add widget to
`mcp-tasks-task-edit--widgets'."
  (if readonly
      ;; Read-only: just insert text
      (progn
        (widget-insert (propertize (format "%s:\n" label) 'face 'bold))
        (widget-insert (or value ""))
        (widget-insert "\n")
        (widget-insert (propertize "---\n" 'face 'shadow)))
    ;; Editable: create widget
    (progn
      (widget-insert (propertize (format "%s:\n" label) 'face 'bold))
      (let ((widget (widget-create 'text
                                   :format "%v"
                                   :value (or value ""))))
        (push (cons field-name widget) mcp-tasks-task-edit--widgets)
        (widget-insert "\n")
        (widget-insert (propertize "---\n" 'face 'shadow))))))

(defun mcp-tasks-task-edit--render-dropdown (label field-name value options &optional readonly)
  "Render a dropdown-style field with LABEL, FIELD-NAME showing VALUE from OPTIONS.
If READONLY is non-nil, render as plain text. Otherwise create a
menu-choice widget and store it in `mcp-tasks-task-edit--widgets'
for later value extraction.

Returns nil. Side effect: inserts text into buffer and may add widget to
`mcp-tasks-task-edit--widgets'."
  (if readonly
      ;; Read-only: just insert text
      (progn
        (widget-insert (propertize (format "%s: " label) 'face 'bold))
        (widget-insert (format "%s\n" (or value ""))))
    ;; Editable: create menu-choice widget
    (let* ((item-args (mapcar (lambda (opt) (list 'item opt)) options))
           (widget (apply #'widget-create 'menu-choice
                         :tag (propertize label 'face 'bold)
                         :value (or value (car options))
                         item-args)))
      (push (cons field-name widget) mcp-tasks-task-edit--widgets)
      (widget-insert "\n"))))

(defun mcp-tasks-task-edit--render-form (task)
  "Render complete form for TASK hash table using widgets.

Returns nil. Side effects: clears and repopulates the buffer with form content,
initializes `mcp-tasks-task-edit--widgets' with created widgets, and moves
point to the first editable widget."
  (let ((inhibit-read-only t)
        (inhibit-modification-hooks t))
    (erase-buffer)
    (remove-overlays)

    ;; Initialize widget storage
    (setq mcp-tasks-task-edit--widgets nil)

    ;; Header
    (widget-insert (propertize (format "Task #%d\n" (gethash "id" task))
                              'face '(:height 1.2 :weight bold)))
    (widget-insert (propertize "═════════════════════════════════════\n"
                              'face 'shadow))
    (widget-insert "\n")

    ;; ID (read-only)
    (mcp-tasks-task-edit--render-field
     "ID" "id" (format "%d" (gethash "id" task)) t)

    ;; Title
    (mcp-tasks-task-edit--render-field
     "Title" "title" (gethash "title" task))

    ;; Type dropdown
    (mcp-tasks-task-edit--render-dropdown
     "Type" "type" (gethash "type" task)
     mcp-tasks-task-edit--type-options)

    ;; Status dropdown
    (mcp-tasks-task-edit--render-dropdown
     "Status" "status" (gethash "status" task)
     mcp-tasks-task-edit--status-options)

    ;; Category dropdown
    (mcp-tasks-task-edit--render-dropdown
     "Category" "category" (gethash "category" task)
     (mcp-tasks-task-edit--get-category-options))

    ;; Parent ID (read-only if present, otherwise editable)
    (when-let ((parent-id (gethash "parent-id" task)))
      (mcp-tasks-task-edit--render-field
       "Parent ID" "parent-id" (format "%d" parent-id) t))

    (widget-insert "\n")

    ;; Description textarea
    (mcp-tasks-task-edit--render-textarea
     "Description" "description" (gethash "description" task))

    (widget-insert "\n")

    ;; Design textarea
    (mcp-tasks-task-edit--render-textarea
     "Design" "design" (gethash "design" task))

    (widget-insert "\n")

    ;; Relations (display each relation if present)
    (let ((relations (gethash "relations" task)))
      (if (and relations (> (length relations) 0))
          (progn
            (widget-insert (propertize "Relations:\n" 'face 'bold))
            (seq-doseq (rel relations)
              (let ((rel-id (gethash "id" rel))
                    (rel-type (gethash "as-type" rel))
                    (relates-to (gethash "relates-to" rel)))
                (widget-insert (format "  [%d] %s task #%d\n"
                                      rel-id rel-type relates-to))))
            (widget-insert "\n"))
        (widget-insert (propertize "Relations: none\n" 'face 'italic))
        (widget-insert "\n")))

    ;; Meta (display as key-value pairs if present)
    (let ((meta (gethash "meta" task)))
      (if (and meta (> (hash-table-count meta) 0))
          (progn
            (widget-insert (propertize "Meta:\n" 'face 'bold))
            (maphash (lambda (key value)
                      (widget-insert (format "  %s %s\n" key value)))
                    meta)
            (widget-insert "\n"))
        (widget-insert (propertize "Meta: none\n" 'face 'italic))
        (widget-insert "\n")))

    (widget-insert "\n")
    (widget-insert (propertize "Commands: C-c C-c to save, C-c C-k to cancel, C-c g to refresh\n"
                              'face 'font-lock-comment-face))

    ;; Enable widgets
    (widget-setup)
    ;; Restore keymap after widget-setup
    (use-local-map mcp-tasks-task-edit-mode-map)
    ;; Ensure buffer remains writable for widget interaction
    (setq buffer-read-only nil)
    (goto-char (point-min))
    ;; Move to first editable widget
    (widget-forward 1)))

(defun mcp-tasks-task-edit--add-field-to-plist (plist field-name field-value)
  "Add FIELD-NAME and FIELD-VALUE to PLIST.
FIELD-NAME should be a string without the leading colon (e.g., \"title\").
FIELD-VALUE is the value to associate with the keyword form of FIELD-NAME.

Returns the updated plist with the new key-value pair added."
  (let ((keyword (intern (concat ":" field-name))))
    (plist-put plist keyword field-value)))

(defun mcp-tasks-task-edit--extract-field-values ()
  "Extract all field values from widgets.

Returns a plist mapping field keywords to their string values.
For example: (:title \"Task Title\" :type \"task\" :status \"open\" ...)."
  (let ((result '()))
    (dolist (field-widget mcp-tasks-task-edit--widgets)
      (let* ((field-name (car field-widget))
             (widget (cdr field-widget))
             (field-value (string-trim (widget-value widget))))
        ;; Add to result
        (setq result (mcp-tasks-task-edit--add-field-to-plist result field-name field-value))))
    result))

(defun mcp-tasks-task-edit--validate-field-values (values)
  "Validate extracted VALUES plist.

Returns nil if all validations pass, or an error message string describing
the first validation failure encountered."
  (let ((title (plist-get values :title)))
    (when (or (not title) (string-empty-p (string-trim title)))
      "Title cannot be empty")))

;;; Interactive commands

(defun mcp-tasks-task-edit-save ()
  "Save task modifications via mcp-tasks CLI.

Returns nil. Side effects: validates field values, calls mcp-tasks update-task
command with changes, refreshes the form on success, or displays error messages
on validation or save failure."
  (interactive)
  (if (not mcp-tasks-task-edit--project-root)
      (message "No project root set for task editor")
    (let* ((values (mcp-tasks-task-edit--extract-field-values))
           (validation-error (mcp-tasks-task-edit--validate-field-values values)))
      (if validation-error
          (message "Validation error: %s" validation-error)
        ;; Convert plist to update-task parameters
        (let ((updates nil)
              (changes-made nil))
          (dolist (field '(:title :type :status :category :description :design))
            (let ((value (plist-get values field)))
              (when value
                (setq updates (plist-put updates field value)
                      changes-made t))))

          (if (not changes-made)
              (progn
                (message "No changes to save")
                (kill-buffer-and-window))
            (let* ((cli-result (mcp-tasks-cli-update-task
                               mcp-tasks-task-edit--project-root
                               mcp-tasks-task-edit--task-id
                               updates))
                   (success (car cli-result))
                   (data (cdr cli-result)))
              (if success
                  (progn
                    (message "Task #%d saved successfully" mcp-tasks-task-edit--task-id)
                    (mcp-tasks-task-edit-refresh))
                (message "Failed to save task #%d: %s" mcp-tasks-task-edit--task-id data)))))))))

(defun mcp-tasks-task-edit-cancel ()
  "Cancel editing and close the task editor window.

Returns the result of `kill-buffer-and-window'. Side effect: kills the current
buffer and closes its window, discarding any unsaved changes."
  (interactive)
  (when (buffer-live-p (current-buffer))
    (kill-buffer-and-window)))

(defun mcp-tasks-task-edit--widget-at-point ()
  "Find the widget at point.

Returns a cons cell (FIELD-NAME . WIDGET) where FIELD-NAME is a string
like \"title\" and WIDGET is the widget object, or nil if point is not
within any widget's bounds."
  (catch 'found
    (dolist (field-widget mcp-tasks-task-edit--widgets)
      (let* ((widget (cdr field-widget))
             (from (widget-get widget :from))
             (to (widget-get widget :to)))
        (when (and from to (<= from (point)) (< (point) to))
          (throw 'found field-widget))))
    nil))

(defun mcp-tasks-task-edit--restore-focus-to-field (field-name)
  "Move point to the widget for FIELD-NAME if it exists.

FIELD-NAME is a string identifying the field (e.g., \"title\").
Returns nil. Side effect: moves point to the beginning of the widget
if found, otherwise point position is unchanged."
  (when-let ((widget (cdr (assoc field-name mcp-tasks-task-edit--widgets))))
    (let ((from (widget-get widget :from)))
      (when from
        (goto-char from)
        (widget-forward 0)))))

(defun mcp-tasks-task-edit-refresh ()
  "Refresh task data from .mcp-tasks/tasks.ednl.
Preserves cursor focus on the same field name and window scroll position.

Returns nil. Side effects: fetches fresh task data via mcp-tasks CLI,
re-renders the form, and attempts to restore cursor position and window
scroll state. Closes the buffer if task is not found."
  (interactive)
  (if (not mcp-tasks-task-edit--project-root)
      (message "No project root set for task editor")
    ;; Capture current state before refresh
    (let* ((current-field (car (mcp-tasks-task-edit--widget-at-point)))
           (window (get-buffer-window (current-buffer)))
           (window-start-pos (when window (window-start window)))
           (cli-result (mcp-tasks-cli-select-tasks
                        mcp-tasks-task-edit--project-root
                        (list :task-id mcp-tasks-task-edit--task-id)))
           (success (car cli-result))
           (data (cdr cli-result))
           (tasks (when success (gethash "tasks" data)))
           (task (when tasks (car tasks))))
      (if (not success)
          (progn
            (message "Failed to load task #%d: %s" mcp-tasks-task-edit--task-id data)
            (kill-buffer-and-window))
        (if (not task)
            (progn
              (message "Task #%d not found. It may have been deleted. Please close this buffer." mcp-tasks-task-edit--task-id)
              (kill-buffer-and-window))
          (setq mcp-tasks-task-edit--original-data task)
          (mcp-tasks-task-edit--render-form task)
          ;; Restore focus to same field if it exists
          (when current-field
            (mcp-tasks-task-edit--restore-focus-to-field current-field))
          ;; Restore scroll position if window still exists and we have a valid position
          (when (and window
                     window-start-pos
                     (window-live-p window))
            (set-window-start window window-start-pos t))
          (message "Task refreshed"))))))

(defun mcp-tasks-task-edit--revert-buffer (&optional _ignore-auto _noconfirm)
  "Revert buffer by refreshing task data.
Arguments are ignored for compatibility with `revert-buffer-function'.

Returns the result of calling `mcp-tasks-task-edit-refresh'."
  (mcp-tasks-task-edit-refresh))

;;; Public API

(defun mcp-tasks-task-edit-open (project-root project-name task-id)
  "Open or switch to task editor for TASK-ID.
PROJECT-ROOT is the directory path containing .mcp-tasks/.
PROJECT-NAME is used for buffer naming.
TASK-ID is the integer task identifier.

Returns the buffer object. Side effect: creates or displays the task
editor buffer, selecting its window if already visible, or displaying
it in a new window."
  (let* ((buffer-name (format "*Task Edit [%s]: #%d*" project-name task-id))
         (buffer (get-buffer buffer-name)))
    (if buffer
        ;; Switch to existing window if it exists (search all frames), otherwise display buffer
        (if-let ((window (get-buffer-window buffer t)))
            (select-window window)
          (display-buffer buffer))
      ;; Create new buffer
      (setq buffer (get-buffer-create buffer-name))
      (with-current-buffer buffer
        (mcp-tasks-task-edit-mode)
        (setq mcp-tasks-task-edit--project-root project-root
              mcp-tasks-task-edit--project-name project-name
              mcp-tasks-task-edit--task-id task-id)
        (mcp-tasks-task-edit-refresh))
      (display-buffer buffer))))

(provide 'mcp-tasks-task-edit)
;;; mcp-tasks-task-edit.el ends here
