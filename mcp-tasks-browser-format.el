;;; mcp-tasks-browser-format.el --- Visual formatting for task browser -*- lexical-binding: t; -*-

;; Copyright (C) 2025
;; SPDX-License-Identifier: EPL-2.0

;;; Commentary:

;; Provides pure formatting functions for task browser visual elements.
;; Includes icon generation, badge formatting, and task heading construction.
;; All functions are stateless and operate only on their inputs.

;;; Code:

;;; Visual Indicator Functions

(defun mcp-tasks-browser--format-type-icon (type)
  "Return type icon for TYPE.
TYPE should be \"story\", \"task\", \"bug\", \"feature\", or \"chore\".
Returns [S], [T], [B], [F], or [C] respectively."
  (pcase type
    ("story" "[S]")
    ("task" "[T]")
    ("bug" "[B]")
    ("feature" "[F]")
    ("chore" "[C]")
    (_ "[?]")))

(defun mcp-tasks-browser--format-status-icon (status)
  "Return status icon for STATUS.
STATUS should be \"open\", \"in-progress\", \"closed\", or \"blocked\".
Returns [ ], [>], [X], or [!] respectively."
  (pcase status
    ("open" "[ ]")
    ("in-progress" "[>]")
    ("closed" "[X]")
    ("blocked" "[!]")
    (_ "[ ]")))

(defun mcp-tasks-browser--format-refinement-badge (meta)
  "Return refinement badge if task is refined.
META is a hash table with task metadata.
Returns \"[R]\" if meta.refined = \"true\", otherwise empty string."
  (if (and meta
           (string= (gethash "refined" meta) "true"))
      "[R]"
    ""))

(defun mcp-tasks-browser--format-relations-badge (relations)
  "Return relations count badge if blocked-by relations exist.
RELATIONS is a list of relation hash tables.
Returns \"↓N\" where N is count of blocked-by relations, else empty string."
  (if (not relations)
      ""
    (let ((blocked-by-count 0))
      (dolist (rel relations)
        (when (string= (gethash "as-type" rel) "blocked-by")
          (setq blocked-by-count (1+ blocked-by-count))))
      (if (> blocked-by-count 0)
          (format "↓%d" blocked-by-count)
        ""))))

(defun mcp-tasks-browser--format-task-heading (task)
  "Format complete heading string for TASK.
TASK is a hash table with keys: id, title, type, status, meta, relations.
Returns formatted string: \"[icon][status] #ID Title [badges]\"."
  (let* ((id (gethash "id" task))
         (title (gethash "title" task))
         (type (gethash "type" task))
         (status (gethash "status" task))
         (meta (gethash "meta" task))
         (relations (gethash "relations" task))
         (type-icon (mcp-tasks-browser--format-type-icon type))
         (status-icon (mcp-tasks-browser--format-status-icon status))
         (refinement-badge (mcp-tasks-browser--format-refinement-badge meta))
         (relations-badge (mcp-tasks-browser--format-relations-badge relations))
         (badges (string-join
                  (seq-filter (lambda (s) (not (string-empty-p s)))
                              (list refinement-badge relations-badge))
                  " ")))
    (format "%s%s #%d %s%s"
            type-icon
            status-icon
            id
            title
            (if (string-empty-p badges) "" (concat " " badges)))))

(provide 'mcp-tasks-browser-format)
;;; mcp-tasks-browser-format.el ends here
