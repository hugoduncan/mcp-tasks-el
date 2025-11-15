;;; mcp-tasks-browser-data.el --- Data processing for task browser -*- lexical-binding: t; -*-

;; Copyright (C) 2025
;; SPDX-License-Identifier: EPL-2.0

;;; Commentary:

;; Provides pure data transformation functions for the task browser.
;; Includes parsing, grouping, sorting, and organizing task data structures.
;; All functions are stateless and operate only on their inputs.

;;; Code:

;;; Data Processing Functions

(defun mcp-tasks-browser--parse-task-data (cli-response)
  "Extract task list from CLI-RESPONSE hash table.
Returns list of task hash tables, or nil if response is invalid."
  (when cli-response
    (gethash "tasks" cli-response)))

(defun mcp-tasks-browser--separate-root-and-children (tasks)
  "Separate TASKS into root-level and children.
Returns cons cell (ROOT-TASKS . CHILD-TASKS) where:
- ROOT-TASKS: tasks without parent-id
- CHILD-TASKS: tasks with parent-id"
  (let ((root-tasks nil)
        (child-tasks nil))
    (dolist (task tasks)
      (if (gethash "parent-id" task)
          (push task child-tasks)
        (push task root-tasks)))
    (cons (nreverse root-tasks) (nreverse child-tasks))))

(defun mcp-tasks-browser--group-children-by-parent (child-tasks)
  "Group CHILD-TASKS by parent-id.
Returns hash table mapping parent-id (integer) to list of child task hashes."
  (let ((groups (make-hash-table :test 'equal)))
    (dolist (task child-tasks)
      (when-let ((parent-id (gethash "parent-id" task)))
        (puthash parent-id (cons task (gethash parent-id groups)) groups)))
    ;; Reverse each list to maintain insertion order
    (maphash (lambda (k v)
               (puthash k (nreverse v) groups))
             groups)
    groups))

(defun mcp-tasks-browser--sort-tasks-by-id (tasks)
  "Sort TASKS by ID ascending.
Returns new sorted list."
  (sort (copy-sequence tasks)
        (lambda (a b)
          (< (gethash "id" a)
             (gethash "id" b)))))

(provide 'mcp-tasks-browser-data)
;;; mcp-tasks-browser-data.el ends here
