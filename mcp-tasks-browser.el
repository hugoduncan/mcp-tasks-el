;;; mcp-tasks-browser.el --- Task tree browser for mcp-tasks -*- lexical-binding: t; -*-

;; Copyright (C) 2025
;; SPDX-License-Identifier: EPL-2.0

;;; Commentary:

;; Provides a standalone magit-section-based task tree browser for viewing
;; and navigating tasks managed by mcp-tasks. Displays a two-level hierarchy
;; of stories and tasks with visual indicators for status, type, and
;; refinement state.

;;; Code:

(require 'magit-section)
(require 'mcp-tasks-custom)
(require 'mcp-tasks-cli)
(require 'mcp-tasks-task-edit)
(require 'mcp-tasks-browser-format)
(require 'mcp-tasks-browser-data)
(require 'mcp-tasks-browser-render)

;;; Forward declarations
(declare-function project-roots "project")

;;; Section Types

(defclass mcp-tasks-browser-task-root-section (magit-section) ())
(defclass mcp-tasks-browser-story-section (magit-section) ())
(defclass mcp-tasks-browser-task-section (magit-section) ())

;;; Buffer-local variables

(defvar-local mcp-tasks-browser--project-id nil
  "The project identifier for this task buffer.")

(defvar-local mcp-tasks-browser--project-root nil
  "The project root directory path for this task buffer.")

(defvar-local mcp-tasks-browser--project-name nil
  "The project name for display purposes.")

;;; Helper functions

(defun mcp-tasks-browser--get-categories ()
  "Get list of available task categories.
Attempts to retrieve categories from mcp-tasks CLI using the prompts
command. Falls back to `mcp-tasks-categories' defcustom if CLI is
unavailable or fails."
  (if (not mcp-tasks-browser--project-root)
      mcp-tasks-categories
    (or (mcp-tasks-cli-get-categories mcp-tasks-browser--project-root)
        mcp-tasks-categories)))

;;; Mode definition

(defvar mcp-tasks-browser-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map magit-section-mode-map)
    (define-key map (kbd "g") #'mcp-tasks-browser-refresh)
    (define-key map (kbd "q") #'mcp-tasks-browser-quit)
    (define-key map (kbd "n") #'magit-section-forward)
    (define-key map (kbd "p") #'magit-section-backward)
    (define-key map (kbd "RET") #'mcp-tasks-browser-edit-at-point)
    (define-key map (kbd "a") #'mcp-tasks-browser-create-task)
    map)
  "Keymap for `mcp-tasks-browser-mode'.")

(define-derived-mode mcp-tasks-browser-mode magit-section-mode "MCP Tasks"
  "Major mode for browsing and editing tasks managed by mcp-tasks.

Key bindings:
  a - Create new task (prompts for title, category, and type)
  g - Refresh task browser
  q - Quit task browser
  n - Move to next section
  p - Move to previous section
  RET - Edit task at point

\\{mcp-tasks-browser-mode-map}"
  :group 'mcp-tasks
  (setq-local revert-buffer-function #'mcp-tasks-browser--revert-buffer)
  (setq buffer-read-only t))

;;; Interactive commands

(defun mcp-tasks-browser-create-task ()
  "Create a new task prompting for title, category, and type.
If point is on a story section, offer to create the task as a child
of that story.  On success, refresh the browser and open the editor
for the newly created task."
  (interactive)
  (if (not mcp-tasks-browser--project-root)
      (message "No project root set for task browser")
    ;; Detect parent-id if on a story section
    (let* ((section (magit-current-section))
           (parent-id (when (and section
                                 (eq (oref section type) 'mcp-tasks-browser-story))
                        (when-let ((task (oref section value)))
                          (gethash "id" task))))
           ;; Prompt for required fields
           (title (read-string "Task title: "))
           (category (completing-read "Category: "
                                      (mcp-tasks-browser--get-categories)
                                      nil t))
           ;; Type defaults to "task" (most common type) via DEF parameter
           (type (completing-read "Type: "
                                  '("task" "bug" "feature" "story" "chore")
                                  nil t nil nil "task")))
      ;; Validate title is non-empty
      (if (string-empty-p (string-trim title))
          (message "Task title cannot be empty")
        ;; Confirm parent-id if detected
        (let* ((use-parent-id (when parent-id
                                (y-or-n-p (format "Create as child of story #%d? " parent-id))))
               (options (list :type type))
               (cli-result (progn
                             (when (and parent-id use-parent-id)
                               (plist-put options :parent-id parent-id))
                             (mcp-tasks-cli-add-task
                              mcp-tasks-browser--project-root
                              title
                              category
                              options)))
               (success (car cli-result))
               (response (cdr cli-result)))
            (if (not success)
                ;; Enhanced error message parsing
                (let ((error-msg (if (stringp response)
                                     response
                                   (format "%s" response))))
                  (cond
                   ((string-match-p "parent.*not found\\|invalid parent" error-msg)
                    (message "Invalid parent task ID #%d: parent task does not exist" parent-id))
                   ((string-match-p "category.*not found\\|invalid category" error-msg)
                    (message "Invalid category '%s'. Please check mcp-tasks configuration." category))
                   (t
                    (message "Failed to create task: %s" error-msg))))
              ;; Extract new task-id from response
              (let ((new-task-id (gethash "id" response)))
                (if (not new-task-id)
                    (message "Failed to extract task ID from response")
                  ;; Refresh browser
                  (mcp-tasks-browser-refresh)
                  ;; Open editor for new task
                  (mcp-tasks-task-edit-open
                   mcp-tasks-browser--project-root
                   mcp-tasks-browser--project-name
                   new-task-id)
                  (message "Created task #%d" new-task-id)))))))))

(defun mcp-tasks-browser--get-task-id-at-point ()
  "Get task-id from the section at point, or nil if not on a task/story section."
  (when-let ((section (magit-current-section)))
    (when (memq (oref section type) '(mcp-tasks-browser-task mcp-tasks-browser-story))
      (when-let ((task (oref section value)))
        (gethash "id" task)))))

(defun mcp-tasks-browser--find-section-by-task-id (task-id)
  "Find and return the section with the given TASK-ID.
Searches recursively through all sections in the buffer.
Returns the section object or nil if not found."
  (when (and task-id (boundp 'magit-root-section) magit-root-section)
    (let ((found nil))
      (cl-labels ((search-section (section)
                    (when (and (not found)
                               (memq (oref section type) '(mcp-tasks-browser-task mcp-tasks-browser-story)))
                      (when-let ((task (oref section value)))
                        (when (equal (gethash "id" task) task-id)
                          (setq found section))))
                    ;; Recursively search children
                    (unless found
                      (dolist (child (oref section children))
                        (search-section child)))))
        (search-section magit-root-section))
      found)))

(defun mcp-tasks-browser-refresh ()
  "Refresh the task tree from .mcp-tasks/tasks.ednl."
  (interactive)
  (if (not mcp-tasks-browser--project-root)
      (message "No project root set for task browser")
    (let* ((cli-result (mcp-tasks-cli-select-tasks
                        mcp-tasks-browser--project-root
                        (list :status "open" :limit mcp-tasks-query-limit)))
           (success (car cli-result))
           (data (cdr cli-result)))
      (if (not success)
          (progn
            (let ((inhibit-read-only t))
              (erase-buffer)
              (magit-insert-section (mcp-tasks-browser-task-root)
                (magit-insert-heading (format "Tasks for %s\n" mcp-tasks-browser--project-name))
                (insert (format "  Error: %s\n" data))))
            (goto-char (point-min)))
        (let ((all-tasks (mcp-tasks-browser--parse-task-data data)))
          (if (not all-tasks)
              (progn
                (let ((inhibit-read-only t))
                  (erase-buffer)
                  (magit-insert-section (mcp-tasks-browser-task-root)
                    (magit-insert-heading (format "Tasks for %s\n" mcp-tasks-browser--project-name))
                    (insert "  No tasks found.\n")))
                (goto-char (point-min)))
            (let* ((saved-task-id (mcp-tasks-browser--get-task-id-at-point))
               (sorted-tasks (mcp-tasks-browser--sort-tasks-by-id all-tasks))
               (separated (mcp-tasks-browser--separate-root-and-children sorted-tasks))
               (root-tasks-initial (car separated))
               (child-tasks (cdr separated))
               (children-map (mcp-tasks-browser--group-children-by-parent child-tasks))
               ;; Handle orphaned children: tasks with parent-id that don't exist in root tasks.
               ;; Orphans occur when:
               ;; - Parent task is filtered out or doesn't exist in the dataset
               ;; - Data inconsistency between child and parent tasks
               ;; Solution: Promote orphaned children to root level for visibility
               (root-task-ids (make-hash-table :test 'equal))
               (orphaned-children nil)
               (valid-children-map (make-hash-table :test 'equal))
               (root-tasks nil)
               (inhibit-read-only t))
          ;; Build set of root task IDs for orphan detection
          (dolist (task root-tasks-initial)
            (puthash (gethash "id" task) t root-task-ids))
          ;; Partition children into valid (parent exists) and orphaned (parent missing)
          (maphash (lambda (parent-id children)
                     (if (gethash parent-id root-task-ids)
                         ;; Parent exists - keep in valid children map
                         (puthash parent-id children valid-children-map)
                       ;; Parent missing - collect as orphaned children
                       (setq orphaned-children (append orphaned-children children))))
                   children-map)
              ;; Combine root tasks with orphaned children for display
              (setq root-tasks (append root-tasks-initial orphaned-children))
              (erase-buffer)
              (mcp-tasks-browser--insert-root-section root-tasks valid-children-map
                                                       mcp-tasks-browser--project-name)
              ;; Restore point to same task if possible, otherwise go to beginning
              (if-let ((target-section (mcp-tasks-browser--find-section-by-task-id saved-task-id)))
                  (goto-char (oref target-section start))
                (goto-char (point-min))))))))))

(defun mcp-tasks-browser-quit ()
  "Close the task browser buffer."
  (interactive)
  (quit-window))

(defun mcp-tasks-browser-edit-at-point ()
  "Open task editor for the task at point."
  (interactive)
  (when-let ((section (magit-current-section)))
    (pcase (oref section type)
      ((or 'mcp-tasks-browser-story 'mcp-tasks-browser-task)
       (when-let* ((task (oref section value))
                   (task-id (gethash "id" task)))
         (mcp-tasks-task-edit-open
          mcp-tasks-browser--project-root
          mcp-tasks-browser--project-name
          task-id)))
      (_ (message "Not on a task or story section")))))

(defun mcp-tasks-browser--revert-buffer (&optional _ignore-auto _noconfirm)
  "Revert buffer by refreshing task list.
Arguments are ignored for compatibility with `revert-buffer-function'."
  (mcp-tasks-browser-refresh))

;;; Project Root Detection

(defun mcp-tasks-browser--current-project-root ()
  "Get project root for current buffer using project.el or projectile.
Returns directory path or nil if not in a project."
  (or
   ;; Try project.el first (built-in)
   (when-let ((project (and (fboundp 'project-current)
                            (project-current))))
     (if (fboundp 'project-root)
         (project-root project)              ; Emacs 29+
       (car (project-roots project))))       ; Emacs 27-28
   ;; Fallback to projectile if available
   (when (fboundp 'projectile-project-root)
     (ignore-errors (projectile-project-root)))))

;;; Public API

(defun mcp-tasks-browser-open (project-id project-root project-name)
  "Open or switch to task browser for PROJECT-ID.
PROJECT-ROOT is the directory path containing .mcp-tasks/.
PROJECT-NAME is used for buffer naming."
  (let* ((buffer-name (format "*MCP Tasks: %s*" project-name))
         (buffer (get-buffer buffer-name)))
    (if buffer
        (switch-to-buffer buffer)
      (setq buffer (get-buffer-create buffer-name))
      (with-current-buffer buffer
        (mcp-tasks-browser-mode)
        (setq mcp-tasks-browser--project-id project-id
              mcp-tasks-browser--project-root project-root
              mcp-tasks-browser--project-name project-name)
        (mcp-tasks-browser-refresh))
      (switch-to-buffer buffer))))

;;;###autoload
(defun mcp-tasks-browser-open-for-current-buffer ()
  "Open task browser for the project containing the current buffer.
Uses project.el or projectile to detect the project root, then opens
the task browser. Shows an error if the current buffer is not part of
any project."
  (interactive)
  (if-let ((project-root (mcp-tasks-browser--current-project-root)))
      (let* ((project-id project-root)
             (project-name (file-name-nondirectory (directory-file-name project-root))))
        (mcp-tasks-browser-open project-id project-root project-name))
    (user-error "Current buffer is not part of any project")))

(provide 'mcp-tasks-browser)
;;; mcp-tasks-browser.el ends here
