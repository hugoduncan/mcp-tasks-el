;;; mcp-tasks-browser-render.el --- Section rendering for task browser -*- lexical-binding: t; -*-

;; Copyright (C) 2025
;; SPDX-License-Identifier: EPL-2.0

;;; Commentary:

;; Provides magit-section rendering functions for the task browser.
;; Handles insertion of task sections, story sections with children,
;; and the root section container.

;;; Code:

(require 'magit-section)
(require 'mcp-tasks-browser-format)
(require 'mcp-tasks-browser-data)

;;; Forward declarations for section types
(declare-function mcp-tasks-browser-task "mcp-tasks-browser")
(declare-function mcp-tasks-browser-story "mcp-tasks-browser")
(declare-function mcp-tasks-browser-task-root "mcp-tasks-browser")

;;; Section Insertion Functions

(defun mcp-tasks-browser--insert-task-section (task &optional indent)
  "Insert a section for TASK.
INDENT is optional number of spaces for indentation (default 0).
TASK is a hash table with task data."
  (let* ((heading (mcp-tasks-browser--format-task-heading task))
         (indent-str (make-string (or indent 0) ?\s)))
    (magit-insert-section (mcp-tasks-browser-task task nil)
      (magit-insert-heading indent-str heading "\n"))))

(defun mcp-tasks-browser--insert-story-section (story children-map &optional indent)
  "Insert a section for STORY with nested children.
STORY is a hash table with story data.
CHILDREN-MAP is a hash table mapping parent-id to child task list.
INDENT is optional number of spaces for indentation (default 0)."
  (let* ((id (gethash "id" story))
         (heading (mcp-tasks-browser--format-task-heading story))
         (indent-str (make-string (or indent 0) ?\s))
         (children (mcp-tasks-browser--sort-tasks-by-id
                    (gethash id children-map))))
    (magit-insert-section (mcp-tasks-browser-story story t)
      (magit-insert-heading indent-str heading "\n")
      ;; Insert child tasks
      (when children
        (dolist (child children)
          (mcp-tasks-browser--insert-task-section child (+ (or indent 0) 2)))))))

(defun mcp-tasks-browser--insert-root-section (root-tasks children-map project-name)
  "Insert root section containing ROOT-TASKS with children.
ROOT-TASKS is a list of task/story hash tables.
CHILDREN-MAP is a hash table mapping parent-id to child task list.
PROJECT-NAME is the project name to display in the heading."
  (magit-insert-section (mcp-tasks-browser-task-root)
    (magit-insert-heading (format "Tasks for %s\n" project-name))
    (if (null root-tasks)
        (insert "  No tasks found.\n")
      (dolist (task root-tasks)
        (let ((id (gethash "id" task))
              (type (gethash "type" task)))
          (if (or (string= type "story")
                  (gethash id children-map))
              (mcp-tasks-browser--insert-story-section task children-map 2)
            (mcp-tasks-browser--insert-task-section task 2)))))))

(provide 'mcp-tasks-browser-render)
;;; mcp-tasks-browser-render.el ends here
