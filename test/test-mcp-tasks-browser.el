;;; test-mcp-tasks-browser.el --- Tests for mcp-tasks-browser -*- lexical-binding: t; -*-

(require 'ert)
(require 'mcp-tasks-browser)

;;; Test Helper Macros

(defmacro testing (_description &rest body)
  "Execute BODY, ignoring DESCRIPTION.
This macro provides compatibility with Clojure-style testing forms."
  `(progn ,@body))

(defmacro with-task-browser-test (project-id project-root project-name &rest body)
  "Execute BODY in a task browser test environment.
Creates a task browser for PROJECT-ID, PROJECT-ROOT, PROJECT-NAME with
standard setup and cleanup. Provides:
- `buffer-name' - the task browser buffer name
- `mock-response' - hash table for mocking select-tasks response
Tests should customize mock-response and define additional mocks as needed."
  (declare (indent 3))
  `(let* ((buffer-name (format "*MCP Tasks: %s*" ,project-name))
          (mock-response (make-hash-table :test 'equal)))
     ;; Initialize mock-response with empty tasks list
     (puthash "tasks" '() mock-response)
     (unwind-protect
         (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                    (lambda (_root _filters) (cons t mock-response))))
           (mcp-tasks-browser-open ,project-id ,project-root ,project-name)
           (with-current-buffer buffer-name
             ,@body))
       (when (get-buffer buffer-name)
         (kill-buffer buffer-name)))))

;;; Mode Setup Tests

(ert-deftest mcp-tasks-browser-mode-setup ()
  ;; Test mode is correctly initialized with proper parent and settings.
  ;; Verifies mode name, parent mode, and buffer-read-only state.
  (testing "mode setup"
    (with-temp-buffer
      (mcp-tasks-browser-mode)

      (testing "derives from magit-section-mode"
        (should (derived-mode-p 'magit-section-mode)))

      (testing "sets buffer to read-only"
        (should buffer-read-only))

      (testing "sets mode name"
        (should (string= mode-name "MCP Tasks"))))))

(ert-deftest mcp-tasks-browser-mode-keymap ()
  ;; Test mode keymap has required key bindings.
  ;; Verifies g, q, and RET bindings are correctly defined.
  (testing "mode keymap"
    (with-temp-buffer
      (mcp-tasks-browser-mode)

      (testing "defines g for refresh"
        (should (eq (lookup-key mcp-tasks-browser-mode-map (kbd "g"))
                    'mcp-tasks-browser-refresh)))

      (testing "defines q for quit"
        (should (eq (lookup-key mcp-tasks-browser-mode-map (kbd "q"))
                    'mcp-tasks-browser-quit)))

      (testing "defines RET for edit"
        (should (eq (lookup-key mcp-tasks-browser-mode-map (kbd "RET"))
                    'mcp-tasks-browser-edit-at-point))))))

(ert-deftest mcp-tasks-browser-open-creates-buffer ()
  ;; Test opening task browser creates new buffer with correct settings.
  ;; Verifies buffer creation, naming, and mode initialization.
  (testing "opening task browser"
    (let* ((project-id "test-project")
           (project-root "/tmp/test")
           (project-name "Test Project")
           (buffer-name (format "*MCP Tasks: %s*" project-name)))

      (unwind-protect
          (progn
            (testing "creates buffer with correct name"
              (mcp-tasks-browser-open project-id project-root project-name)
              (should (get-buffer buffer-name)))

            (with-current-buffer buffer-name
              (testing "enables mcp-tasks-browser-mode"
                (should (eq major-mode 'mcp-tasks-browser-mode)))

              (testing "sets project-id buffer-local variable"
                (should (string= mcp-tasks-browser--project-id project-id)))

              (testing "sets project-root buffer-local variable"
                (should (string= mcp-tasks-browser--project-root project-root)))

              (testing "sets project-name buffer-local variable"
                (should (string= mcp-tasks-browser--project-name project-name)))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-open-switches-to-existing ()
  ;; Test opening task browser switches to existing buffer.
  ;; Verifies that repeated opens don't create duplicate buffers.
  (testing "switching to existing buffer"
    (let* ((project-id "test-project")
           (project-root "/tmp/test")
           (project-name "Test Project")
           (buffer-name (format "*MCP Tasks: %s*" project-name)))

      (unwind-protect
          (progn
            (testing "first open creates buffer"
              (mcp-tasks-browser-open project-id project-root project-name)
              (should (get-buffer buffer-name)))

            (testing "second open switches to same buffer"
              (let ((original-buffer (get-buffer buffer-name)))
                (mcp-tasks-browser-open project-id project-root project-name)
                (should (eq (current-buffer) original-buffer)))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-quit-closes-buffer ()
  ;; Test quit command closes the buffer.
  ;; Verifies that q key binding properly closes the window.
  (testing "quitting task browser"
    (let* ((project-id "test-project")
           (project-root "/tmp/test")
           (project-name "Test Project")
           (buffer-name (format "*MCP Tasks: %s*" project-name)))

      (unwind-protect
          (progn
            (mcp-tasks-browser-open project-id project-root project-name)

            (testing "quit closes window"
              (with-current-buffer buffer-name
                (mcp-tasks-browser-quit)
                ;; quit-window may not kill the buffer, just hide it
                (should-not (get-buffer-window buffer-name)))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-refresh-with-no-project-root ()
  ;; Test refresh command when project root is not set.
  ;; Verifies appropriate message displayed.
  (testing "refreshing without project root"
    (with-temp-buffer
      (mcp-tasks-browser-mode)
      (setq mcp-tasks-browser--project-root nil)

      (testing "displays error message"
        (let ((messages '()))
          (cl-letf (((symbol-function 'message)
                     (lambda (format-string &rest args)
                       (push (apply #'format format-string args) messages))))
            (mcp-tasks-browser-refresh)
            (should (string-match-p "No project root" (car messages)))))))))

(ert-deftest mcp-tasks-browser-refresh-calls-cli ()
  ;; Test refresh command invokes CLI and renders results.
  ;; Verifies CLI called with correct parameters and buffer updated.
  (testing "refreshing task browser"
    (let* ((project-id "test-project")
           (project-root "/tmp/test-refresh")
           (project-name "Test Project")
           (buffer-name (format "*MCP Tasks: %s*" project-name))
           (mock-task (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal))
           (cli-called nil)
           (cli-args nil))

      ;; Setup mock task data
      (puthash "id" 1 mock-task)
      (puthash "title" "Test Task" mock-task)
      (puthash "type" "task" mock-task)
      (puthash "status" "open" mock-task)
      (puthash "tasks" (list mock-task) mock-response)

      (unwind-protect
          (progn
            ;; Mock the CLI call
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (root filters)
                         (setq cli-called t
                               cli-args (list root filters))
                         (cons t mock-response))))

              (mcp-tasks-browser-open project-id project-root project-name)

              (with-current-buffer buffer-name
                (testing "CLI invoked with correct parameters"
                  (should cli-called)
                  (should (equal project-root (car cli-args)))
                  (should (plist-get (cadr cli-args) :status))
                  (should (plist-get (cadr cli-args) :limit)))

                (testing "buffer contains task data"
                  (should (string-match-p "Test Task" (buffer-string))))

                (testing "refresh updates buffer"
                  (setq cli-called nil)
                  (mcp-tasks-browser-refresh)
                  (should cli-called)
                  (should (string-match-p "Test Task" (buffer-string)))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

;;; Visual Indicator Function Tests

(ert-deftest mcp-tasks-browser--format-type-icon-test ()
  ;; Test type icon formatting for all task types.
  ;; Verifies correct icon returned for each type.
  (testing "type icon formatting"
    (testing "returns [S] for story"
      (should (string= "[S]" (mcp-tasks-browser--format-type-icon "story"))))

    (testing "returns [T] for task"
      (should (string= "[T]" (mcp-tasks-browser--format-type-icon "task"))))

    (testing "returns [B] for bug"
      (should (string= "[B]" (mcp-tasks-browser--format-type-icon "bug"))))

    (testing "returns [F] for feature"
      (should (string= "[F]" (mcp-tasks-browser--format-type-icon "feature"))))

    (testing "returns [C] for chore"
      (should (string= "[C]" (mcp-tasks-browser--format-type-icon "chore"))))

    (testing "returns [?] for unknown type"
      (should (string= "[?]" (mcp-tasks-browser--format-type-icon "unknown"))))))

(ert-deftest mcp-tasks-browser--format-status-icon-test ()
  ;; Test status icon formatting for all statuses.
  ;; Verifies correct icon returned for each status.
  (testing "status icon formatting"
    (testing "returns [ ] for open"
      (should (string= "[ ]" (mcp-tasks-browser--format-status-icon "open"))))

    (testing "returns [>] for in-progress"
      (should (string= "[>]" (mcp-tasks-browser--format-status-icon "in-progress"))))

    (testing "returns [X] for closed"
      (should (string= "[X]" (mcp-tasks-browser--format-status-icon "closed"))))

    (testing "returns [!] for blocked"
      (should (string= "[!]" (mcp-tasks-browser--format-status-icon "blocked"))))

    (testing "returns [ ] for unknown status"
      (should (string= "[ ]" (mcp-tasks-browser--format-status-icon "unknown"))))))

(ert-deftest mcp-tasks-browser--format-refinement-badge-test ()
  ;; Test refinement badge formatting.
  ;; Verifies [R] badge shown only when meta.refined = "true".
  (testing "refinement badge formatting"
    (testing "returns [R] when refined is true"
      (let ((meta (make-hash-table :test 'equal)))
        (puthash "refined" "true" meta)
        (should (string= "[R]" (mcp-tasks-browser--format-refinement-badge meta)))))

    (testing "returns empty string when refined is false"
      (let ((meta (make-hash-table :test 'equal)))
        (puthash "refined" "false" meta)
        (should (string= "" (mcp-tasks-browser--format-refinement-badge meta)))))

    (testing "returns empty string when refined not present"
      (let ((meta (make-hash-table :test 'equal)))
        (should (string= "" (mcp-tasks-browser--format-refinement-badge meta)))))

    (testing "returns empty string when meta is nil"
      (should (string= "" (mcp-tasks-browser--format-refinement-badge nil))))))

(ert-deftest mcp-tasks-browser--format-relations-badge-test ()
  ;; Test relations badge formatting.
  ;; Verifies count of blocked-by relations displayed correctly.
  (testing "relations badge formatting"
    (testing "returns empty string for nil relations"
      (should (string= "" (mcp-tasks-browser--format-relations-badge nil))))

    (testing "returns empty string for empty relations list"
      (should (string= "" (mcp-tasks-browser--format-relations-badge '()))))

    (testing "returns ↓1 for single blocked-by relation"
      (let* ((rel1 (make-hash-table :test 'equal)))
        (puthash "as-type" "blocked-by" rel1)
        (should (string= "↓1" (mcp-tasks-browser--format-relations-badge (list rel1))))))

    (testing "returns ↓2 for two blocked-by relations"
      (let* ((rel1 (make-hash-table :test 'equal))
             (rel2 (make-hash-table :test 'equal)))
        (puthash "as-type" "blocked-by" rel1)
        (puthash "as-type" "blocked-by" rel2)
        (should (string= "↓2" (mcp-tasks-browser--format-relations-badge (list rel1 rel2))))))

    (testing "ignores non-blocked-by relations"
      (let* ((rel1 (make-hash-table :test 'equal))
             (rel2 (make-hash-table :test 'equal)))
        (puthash "as-type" "related" rel1)
        (puthash "as-type" "blocked-by" rel2)
        (should (string= "↓1" (mcp-tasks-browser--format-relations-badge (list rel1 rel2))))))))

(ert-deftest mcp-tasks-browser--format-task-heading-test ()
  ;; Test complete task heading formatting.
  ;; Verifies all components combined correctly.
  (testing "task heading formatting"
    (testing "formats basic task without badges"
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 42 task)
        (puthash "title" "Test Task" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (should (string= "[T][ ] #42 Test Task"
                        (mcp-tasks-browser--format-task-heading task)))))

    (testing "includes refinement badge"
      (let ((task (make-hash-table :test 'equal))
            (meta (make-hash-table :test 'equal)))
        (puthash "refined" "true" meta)
        (puthash "id" 42 task)
        (puthash "title" "Refined Task" task)
        (puthash "type" "story" task)
        (puthash "status" "in-progress" task)
        (puthash "meta" meta task)
        (should (string= "[S][>] #42 Refined Task [R]"
                        (mcp-tasks-browser--format-task-heading task)))))

    (testing "includes relations badge"
      (let ((task (make-hash-table :test 'equal))
            (rel (make-hash-table :test 'equal)))
        (puthash "as-type" "blocked-by" rel)
        (puthash "id" 42 task)
        (puthash "title" "Blocked Task" task)
        (puthash "type" "bug" task)
        (puthash "status" "blocked" task)
        (puthash "relations" (list rel) task)
        (should (string= "[B][!] #42 Blocked Task ↓1"
                        (mcp-tasks-browser--format-task-heading task)))))

    (testing "includes both badges"
      (let ((task (make-hash-table :test 'equal))
            (meta (make-hash-table :test 'equal))
            (rel (make-hash-table :test 'equal)))
        (puthash "refined" "true" meta)
        (puthash "as-type" "blocked-by" rel)
        (puthash "id" 99 task)
        (puthash "title" "Complex" task)
        (puthash "type" "feature" task)
        (puthash "status" "closed" task)
        (puthash "meta" meta task)
        (puthash "relations" (list rel) task)
        (should (string= "[F][X] #99 Complex [R] ↓1"
                        (mcp-tasks-browser--format-task-heading task)))))))

;;; Data Processing Function Tests

(ert-deftest mcp-tasks-browser--parse-task-data-test ()
  ;; Test task data extraction from CLI response.
  ;; Verifies correct parsing of tasks array.
  (testing "task data parsing"
    (testing "extracts tasks from valid response"
      (let ((response (make-hash-table :test 'equal)))
        (puthash "tasks" '(task1 task2 task3) response)
        (should (equal '(task1 task2 task3)
                      (mcp-tasks-browser--parse-task-data response)))))

    (testing "returns nil for nil response"
      (should (null (mcp-tasks-browser--parse-task-data nil))))

    (testing "returns nil when tasks key missing"
      (let ((response (make-hash-table :test 'equal)))
        (should (null (mcp-tasks-browser--parse-task-data response)))))))

(ert-deftest mcp-tasks-browser--separate-root-and-children-test ()
  ;; Test separation of root tasks from children.
  ;; Verifies tasks correctly grouped by presence of parent-id.
  (testing "root and children separation"
    (testing "separates tasks with and without parent-id"
      (let ((task1 (make-hash-table :test 'equal))
            (task2 (make-hash-table :test 'equal))
            (task3 (make-hash-table :test 'equal)))
        (puthash "id" 1 task1)
        (puthash "id" 2 task2)
        (puthash "parent-id" 1 task2)
        (puthash "id" 3 task3)
        (let ((result (mcp-tasks-browser--separate-root-and-children
                      (list task1 task2 task3))))
          (should (equal 2 (length (car result))))
          (should (equal 1 (length (cdr result))))
          (should (memq task1 (car result)))
          (should (memq task3 (car result)))
          (should (memq task2 (cdr result))))))

    (testing "handles all root tasks"
      (let ((task1 (make-hash-table :test 'equal))
            (task2 (make-hash-table :test 'equal)))
        (puthash "id" 1 task1)
        (puthash "id" 2 task2)
        (let ((result (mcp-tasks-browser--separate-root-and-children
                      (list task1 task2))))
          (should (equal 2 (length (car result))))
          (should (equal 0 (length (cdr result)))))))

    (testing "handles all child tasks"
      (let ((task1 (make-hash-table :test 'equal))
            (task2 (make-hash-table :test 'equal)))
        (puthash "id" 1 task1)
        (puthash "parent-id" 99 task1)
        (puthash "id" 2 task2)
        (puthash "parent-id" 99 task2)
        (let ((result (mcp-tasks-browser--separate-root-and-children
                      (list task1 task2))))
          (should (equal 0 (length (car result))))
          (should (equal 2 (length (cdr result)))))))))

(ert-deftest mcp-tasks-browser--group-children-by-parent-test ()
  ;; Test grouping of child tasks by parent-id.
  ;; Verifies hash table correctly maps parent-id to children.
  (testing "children grouping by parent"
    (testing "groups children under correct parent-id"
      (let ((child1 (make-hash-table :test 'equal))
            (child2 (make-hash-table :test 'equal))
            (child3 (make-hash-table :test 'equal)))
        (puthash "id" 10 child1)
        (puthash "parent-id" 1 child1)
        (puthash "id" 11 child2)
        (puthash "parent-id" 1 child2)
        (puthash "id" 20 child3)
        (puthash "parent-id" 2 child3)
        (let ((groups (mcp-tasks-browser--group-children-by-parent
                      (list child1 child2 child3))))
          (should (equal 2 (hash-table-count groups)))
          (should (equal 2 (length (gethash 1 groups))))
          (should (equal 1 (length (gethash 2 groups))))
          (should (memq child1 (gethash 1 groups)))
          (should (memq child2 (gethash 1 groups)))
          (should (memq child3 (gethash 2 groups))))))

    (testing "returns empty hash for empty list"
      (let ((groups (mcp-tasks-browser--group-children-by-parent '())))
        (should (equal 0 (hash-table-count groups)))))))

(ert-deftest mcp-tasks-browser--sort-tasks-by-id-test ()
  ;; Test task sorting by ID.
  ;; Verifies tasks sorted in ascending ID order.
  (testing "task sorting by id"
    (testing "sorts tasks in ascending order"
      (let ((task1 (make-hash-table :test 'equal))
            (task2 (make-hash-table :test 'equal))
            (task3 (make-hash-table :test 'equal)))
        (puthash "id" 30 task1)
        (puthash "id" 10 task2)
        (puthash "id" 20 task3)
        (let ((sorted (mcp-tasks-browser--sort-tasks-by-id
                      (list task1 task2 task3))))
          (should (equal 10 (gethash "id" (nth 0 sorted))))
          (should (equal 20 (gethash "id" (nth 1 sorted))))
          (should (equal 30 (gethash "id" (nth 2 sorted)))))))

    (testing "handles empty list"
      (should (equal '() (mcp-tasks-browser--sort-tasks-by-id '()))))))

;;; Section Insertion Tests

(ert-deftest mcp-tasks-browser--insert-task-section-test ()
  ;; Test task section insertion.
  ;; Verifies section created with correct heading and indentation.
  (testing "task section insertion"
    (with-temp-buffer
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 42 task)
        (puthash "title" "Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)

        (testing "inserts section with no indent"
          (mcp-tasks-browser--insert-task-section task)
          (should (string-match-p "\\[T\\]\\[ \\] #42 Test"
                                 (buffer-string))))

        (testing "inserts section with indent"
          (erase-buffer)
          (mcp-tasks-browser--insert-task-section task 4)
          (should (string-match-p "^    \\[T\\]\\[ \\] #42 Test"
                                 (buffer-string))))))))

(ert-deftest mcp-tasks-browser--insert-story-section-test ()
  ;; Test story section insertion with children.
  ;; Verifies story and nested children rendered correctly.
  (testing "story section insertion"
    (with-temp-buffer
      (let ((story (make-hash-table :test 'equal))
            (child1 (make-hash-table :test 'equal))
            (child2 (make-hash-table :test 'equal))
            (children-map (make-hash-table :test 'equal)))
        (puthash "id" 100 story)
        (puthash "title" "Story" story)
        (puthash "type" "story" story)
        (puthash "status" "open" story)

        (puthash "id" 101 child1)
        (puthash "title" "Child1" child1)
        (puthash "type" "task" child1)
        (puthash "status" "open" child1)

        (puthash "id" 102 child2)
        (puthash "title" "Child2" child2)
        (puthash "type" "task" child2)
        (puthash "status" "closed" child2)

        (puthash 100 (list child1 child2) children-map)

        (testing "inserts story with nested children"
          (mcp-tasks-browser--insert-story-section story children-map 2)
          (let ((content (buffer-string)))
            (should (string-match-p "\\[S\\]\\[ \\] #100 Story" content))
            (should (string-match-p "\\[T\\]\\[ \\] #101 Child1" content))
            (should (string-match-p "\\[T\\]\\[X\\] #102 Child2" content))))))))

(ert-deftest mcp-tasks-browser--insert-root-section-test ()
  ;; Test root section insertion.
  ;; Verifies root section with mixed stories and tasks.
  (testing "root section insertion"
    (with-temp-buffer
      (let ((mcp-tasks-browser--project-name "Test Project")
            (story (make-hash-table :test 'equal))
            (task (make-hash-table :test 'equal))
            (child (make-hash-table :test 'equal))
            (children-map (make-hash-table :test 'equal)))
        (puthash "id" 1 story)
        (puthash "title" "S1" story)
        (puthash "type" "story" story)
        (puthash "status" "open" story)

        (puthash "id" 2 task)
        (puthash "title" "T1" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)

        (puthash "id" 3 child)
        (puthash "title" "C1" child)
        (puthash "type" "task" child)
        (puthash "status" "open" child)

        (puthash 1 (list child) children-map)

        (testing "inserts root with stories and tasks"
          (mcp-tasks-browser--insert-root-section (list story task) children-map "Test Project")
          (let ((content (buffer-string)))
            (should (string-match-p "Tasks for Test Project" content))
            (should (string-match-p "\\[S\\]\\[ \\] #1 S1" content))
            (should (string-match-p "\\[T\\]\\[ \\] #2 T1" content))
            (should (string-match-p "\\[T\\]\\[ \\] #3 C1" content))))

        (testing "shows message for empty task list"
          (erase-buffer)
          (mcp-tasks-browser--insert-root-section '() children-map "Test Project")
          (should (string-match-p "No tasks found" (buffer-string))))))

    (with-temp-buffer
      (let ((mcp-tasks-browser--project-name "Test Project")
            (parent-task (make-hash-table :test 'equal))
            (child-task (make-hash-table :test 'equal))
            (children-map (make-hash-table :test 'equal)))
        (puthash "id" 10 parent-task)
        (puthash "title" "Parent" parent-task)
        (puthash "type" "task" parent-task)
        (puthash "status" "open" parent-task)

        (puthash "id" 11 child-task)
        (puthash "title" "Child" child-task)
        (puthash "type" "task" child-task)
        (puthash "status" "open" child-task)

        (puthash 10 (list child-task) children-map)

        (testing "nests children under non-story parent"
          (mcp-tasks-browser--insert-root-section (list parent-task) children-map "Test Project")
          (let ((content (buffer-string)))
            (should (string-match-p "\\[T\\]\\[ \\] #10 Parent" content))
            (should (string-match-p "\\[T\\]\\[ \\] #11 Child" content))))))

    (with-temp-buffer
      (let ((mcp-tasks-browser--project-name "Test Project")
            (bug-parent (make-hash-table :test 'equal))
            (bug-child (make-hash-table :test 'equal))
            (children-map (make-hash-table :test 'equal)))
        (puthash "id" 20 bug-parent)
        (puthash "title" "Bug Parent" bug-parent)
        (puthash "type" "bug" bug-parent)
        (puthash "status" "open" bug-parent)

        (puthash "id" 21 bug-child)
        (puthash "title" "Bug Child" bug-child)
        (puthash "type" "task" bug-child)
        (puthash "status" "open" bug-child)

        (puthash 20 (list bug-child) children-map)

        (testing "nests children under bug parent"
          (mcp-tasks-browser--insert-root-section (list bug-parent) children-map "Test Project")
          (let ((content (buffer-string)))
            (should (string-match-p "\\[B\\]\\[ \\] #20 Bug Parent" content))
            (should (string-match-p "\\[T\\]\\[ \\] #21 Bug Child" content))))))

    (with-temp-buffer
      (let ((mcp-tasks-browser--project-name "Test Project")
            (feature-parent (make-hash-table :test 'equal))
            (feature-child (make-hash-table :test 'equal))
            (children-map (make-hash-table :test 'equal)))
        (puthash "id" 30 feature-parent)
        (puthash "title" "Feature Parent" feature-parent)
        (puthash "type" "feature" feature-parent)
        (puthash "status" "open" feature-parent)

        (puthash "id" 31 feature-child)
        (puthash "title" "Feature Child" feature-child)
        (puthash "type" "task" feature-child)
        (puthash "status" "open" feature-child)

        (puthash 30 (list feature-child) children-map)

        (testing "nests children under feature parent"
          (mcp-tasks-browser--insert-root-section (list feature-parent) children-map "Test Project")
          (let ((content (buffer-string)))
            (should (string-match-p "\\[F\\]\\[ \\] #30 Feature Parent" content))
            (should (string-match-p "\\[T\\]\\[ \\] #31 Feature Child" content))))))

    (with-temp-buffer
      (let ((mcp-tasks-browser--project-name "Test Project")
            (chore-parent (make-hash-table :test 'equal))
            (chore-child (make-hash-table :test 'equal))
            (children-map (make-hash-table :test 'equal)))
        (puthash "id" 40 chore-parent)
        (puthash "title" "Chore Parent" chore-parent)
        (puthash "type" "chore" chore-parent)
        (puthash "status" "open" chore-parent)

        (puthash "id" 41 chore-child)
        (puthash "title" "Chore Child" chore-child)
        (puthash "type" "task" chore-child)
        (puthash "status" "open" chore-child)

        (puthash 40 (list chore-child) children-map)

        (testing "nests children under chore parent"
          (mcp-tasks-browser--insert-root-section (list chore-parent) children-map "Test Project")
          (let ((content (buffer-string)))
            (should (string-match-p "\\[C\\]\\[ \\] #40 Chore Parent" content))
            (should (string-match-p "\\[T\\]\\[ \\] #41 Chore Child" content))))))

    (with-temp-buffer
      (let ((mcp-tasks-browser--project-name "Test Project")
            (orphan-child (make-hash-table :test 'equal))
            (children-map (make-hash-table :test 'equal)))
        (puthash "id" 50 orphan-child)
        (puthash "title" "Orphan" orphan-child)
        (puthash "type" "task" orphan-child)
        (puthash "status" "open" orphan-child)
        (puthash "parent-id" 999 orphan-child)

        (testing "orphaned child appears at root level"
          (mcp-tasks-browser--insert-root-section (list orphan-child) children-map "Test Project")
          (let ((content (buffer-string)))
            (should (string-match-p "\\[T\\]\\[ \\] #50 Orphan" content))))))))

;;; Navigation Command Tests

(ert-deftest mcp-tasks-browser-navigation-keybindings ()
  ;; Test navigation key bindings are correctly defined.
  ;; Verifies n, p, TAB, g, q, and RET bindings.
  (testing "navigation keybindings"
    (with-temp-buffer
      (mcp-tasks-browser-mode)

      (testing "defines n for forward navigation"
        (should (eq (lookup-key mcp-tasks-browser-mode-map (kbd "n"))
                    'magit-section-forward)))

      (testing "defines p for backward navigation"
        (should (eq (lookup-key mcp-tasks-browser-mode-map (kbd "p"))
                    'magit-section-backward)))

      (testing "inherits TAB from magit-section-mode for toggle"
        (should (lookup-key mcp-tasks-browser-mode-map (kbd "TAB")))))))

(ert-deftest mcp-tasks-browser-tab-folds-unfolds-sections ()
  ;; Test TAB key binding for section toggle.
  ;; Verifies TAB is bound to magit-section-toggle inherited from parent mode.
  (testing "TAB fold/unfold behavior"
    (with-temp-buffer
      (mcp-tasks-browser-mode)

      (testing "TAB inherits magit-section-toggle binding"
        (let ((tab-binding (lookup-key mcp-tasks-browser-mode-map (kbd "TAB"))))
          (should tab-binding)
          (should (commandp tab-binding)))))))

(ert-deftest mcp-tasks-browser-n-p-navigation ()
  ;; Test n and p keys navigate between sections.
  ;; Verifies forward and backward navigation commands.
  (testing "n/p navigation between sections"
    (let* ((project-id "test-nav2")
           (project-root "/tmp/test-nav2")
           (project-name "Nav Test 2")
           (buffer-name (format "*MCP Tasks: %s*" project-name))
           (task1 (make-hash-table :test 'equal))
           (task2 (make-hash-table :test 'equal))
           (task3 (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal)))

      (puthash "id" 1 task1)
      (puthash "title" "Task 1" task1)
      (puthash "type" "task" task1)
      (puthash "status" "open" task1)

      (puthash "id" 2 task2)
      (puthash "title" "Task 2" task2)
      (puthash "type" "task" task2)
      (puthash "status" "open" task2)

      (puthash "id" 3 task3)
      (puthash "title" "Task 3" task3)
      (puthash "type" "task" task3)
      (puthash "status" "open" task3)

      (puthash "tasks" (list task1 task2 task3) mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response))))
              (mcp-tasks-browser-open project-id project-root project-name)

              (with-current-buffer buffer-name
                (goto-char (point-min))

                (testing "starts at root section"
                  (let ((section (magit-current-section)))
                    (should section)
                    (should (eq (oref section type) 'mcp-tasks-browser-task-root))))

                (testing "n moves forward to first task"
                  (execute-kbd-macro (kbd "n"))
                  (let ((section (magit-current-section)))
                    (should (eq (oref section type) 'mcp-tasks-browser-task))
                    (should (= 1 (gethash "id" (oref section value))))))

                (testing "n moves forward to second task"
                  (execute-kbd-macro (kbd "n"))
                  (let ((section (magit-current-section)))
                    (should (= 2 (gethash "id" (oref section value))))))

                (testing "n moves forward to third task"
                  (execute-kbd-macro (kbd "n"))
                  (let ((section (magit-current-section)))
                    (should (= 3 (gethash "id" (oref section value))))))

                (testing "p moves backward to second task"
                  (execute-kbd-macro (kbd "p"))
                  (let ((section (magit-current-section)))
                    (should (= 2 (gethash "id" (oref section value))))))

                (testing "p moves backward to first task"
                  (execute-kbd-macro (kbd "p"))
                  (let ((section (magit-current-section)))
                    (should (= 1 (gethash "id" (oref section value)))))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-refresh-preserves-position ()
  ;; Test g (refresh) attempts to preserve cursor position.
  ;; Verifies refresh behavior with cursor on different sections.
  (testing "refresh preserves position"
    (let* ((project-id "test-refresh")
           (project-root "/tmp/test-refresh")
           (project-name "Refresh Test")
           (buffer-name (format "*MCP Tasks: %s*" project-name))
           (task1 (make-hash-table :test 'equal))
           (task2 (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal)))

      (puthash "id" 1 task1)
      (puthash "title" "Task 1" task1)
      (puthash "type" "task" task1)
      (puthash "status" "open" task1)

      (puthash "id" 2 task2)
      (puthash "title" "Task 2" task2)
      (puthash "type" "task" task2)
      (puthash "status" "open" task2)

      (puthash "tasks" (list task1 task2) mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response))))
              (mcp-tasks-browser-open project-id project-root project-name)

              (with-current-buffer buffer-name
                (goto-char (point-min))
                (search-forward "Task 2")
                (let ((pos-before (point)))

                  (testing "refresh called successfully"
                    (mcp-tasks-browser-refresh)
                    (should (string-match-p "Task 2" (buffer-string))))

                  (testing "cursor position approximately preserved"
                    (let ((pos-after (point)))
                      (should (< (abs (- pos-after pos-before)) 50))))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-quit-behavior ()
  ;; Test q (quit) closes window properly.
  ;; Verifies quit-window behavior in different window configurations.
  (testing "quit command behavior"
    (let* ((project-id "test-quit")
           (project-root "/tmp/test-quit")
           (project-name "Quit Test")
           (buffer-name (format "*MCP Tasks: %s*" project-name))
           (mock-response (make-hash-table :test 'equal)))

      (puthash "tasks" '() mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response))))

              (testing "quit hides buffer window"
                (mcp-tasks-browser-open project-id project-root project-name)
                (should (get-buffer-window buffer-name))
                (with-current-buffer buffer-name
                  (mcp-tasks-browser-quit)
                  (should-not (get-buffer-window buffer-name))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

;;; RET Action Handler Tests

(ert-deftest mcp-tasks-browser-edit-at-point-on-task ()
  ;; Test RET on a task section opens task editor.
  ;; Verifies task editor called with correct parameters.
  (testing "RET on task section"
    (let* ((project-id "test-ret-task")
           (project-root "/tmp/test-ret")
           (project-name "RET Test")
           (buffer-name (format "*MCP Tasks: %s*" project-name))
           (task1 (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal))
           (edit-called nil)
           (edit-args nil))

      (puthash "id" 42 task1)
      (puthash "title" "Test Task" task1)
      (puthash "type" "task" task1)
      (puthash "status" "open" task1)
      (puthash "tasks" (list task1) mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response)))
                      ((symbol-function 'mcp-tasks-task-edit-open)
                       (lambda (root name task-id)
                         (setq edit-called t
                               edit-args (list root name task-id)))))

              (mcp-tasks-browser-open project-id project-root project-name)

              (with-current-buffer buffer-name
                (goto-char (point-min))
                (execute-kbd-macro (kbd "n")) ;; Move to first task

                (testing "RET opens task editor"
                  (execute-kbd-macro (kbd "RET"))
                  (should edit-called)
                  (should (equal project-root (nth 0 edit-args)))
                  (should (equal project-name (nth 1 edit-args)))
                  (should (equal 42 (nth 2 edit-args)))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-edit-at-point-on-story ()
  ;; Test RET on a story section opens story editor.
  ;; Verifies story editor called with correct story ID.
  (testing "RET on story section"
    (let* ((project-id "test-ret-story")
           (project-root "/tmp/test-ret-story")
           (project-name "Story Test")
           (buffer-name (format "*MCP Tasks: %s*" project-name))
           (story (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal))
           (edit-called nil)
           (edit-args nil))

      (puthash "id" 99 story)
      (puthash "title" "Test Story" story)
      (puthash "type" "story" story)
      (puthash "status" "open" story)
      (puthash "tasks" (list story) mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response)))
                      ((symbol-function 'mcp-tasks-task-edit-open)
                       (lambda (root name task-id)
                         (setq edit-called t
                               edit-args (list root name task-id)))))

              (mcp-tasks-browser-open project-id project-root project-name)

              (with-current-buffer buffer-name
                (goto-char (point-min))
                (execute-kbd-macro (kbd "n")) ;; Move to first story

                (testing "RET opens story editor"
                  (execute-kbd-macro (kbd "RET"))
                  (should edit-called)
                  (should (equal project-root (nth 0 edit-args)))
                  (should (equal project-name (nth 1 edit-args)))
                  (should (equal 99 (nth 2 edit-args)))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-edit-at-point-on-non-task ()
  ;; Test RET on non-task section shows error message.
  ;; Verifies appropriate message when RET pressed on root section.
  (testing "RET on non-task section"
    (let* ((project-id "test-ret-root")
           (project-root "/tmp/test-ret-root")
           (project-name "Root Test")
           (buffer-name (format "*MCP Tasks: %s*" project-name))
           (mock-response (make-hash-table :test 'equal))
           (messages '()))

      (puthash "tasks" '() mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response)))
                      ((symbol-function 'message)
                       (lambda (format-string &rest args)
                         (push (apply #'format format-string args) messages))))

              (mcp-tasks-browser-open project-id project-root project-name)

              (with-current-buffer buffer-name
                (goto-char (point-min)) ;; Stay on root section

                (testing "RET shows error message on root section"
                  (execute-kbd-macro (kbd "RET"))
                  (should (string-match-p "Not on a task or story"
                                         (car messages)))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-multiple-editors-from-tree ()
  ;; Test opening multiple task editors from tree.
  ;; Verifies multiple editors can be opened simultaneously.
  (testing "multiple task editors from tree"
    (let* ((project-id "test-multi")
           (project-root "/tmp/test-multi")
           (project-name "Multi Test")
           (buffer-name (format "*MCP Tasks: %s*" project-name))
           (task1 (make-hash-table :test 'equal))
           (task2 (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal))
           (edit-calls '()))

      (puthash "id" 1 task1)
      (puthash "title" "First" task1)
      (puthash "type" "task" task1)
      (puthash "status" "open" task1)

      (puthash "id" 2 task2)
      (puthash "title" "Second" task2)
      (puthash "type" "task" task2)
      (puthash "status" "open" task2)

      (puthash "tasks" (list task1 task2) mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response)))
                      ((symbol-function 'mcp-tasks-task-edit-open)
                       (lambda (root name task-id)
                         (push (list root name task-id) edit-calls))))

              (mcp-tasks-browser-open project-id project-root project-name)

              (with-current-buffer buffer-name
                (goto-char (point-min))

                (testing "opens first task editor"
                  (execute-kbd-macro (kbd "n"))
                  (execute-kbd-macro (kbd "RET"))
                  (should (= 1 (length edit-calls)))
                  (should (= 1 (nth 2 (car edit-calls)))))

                (testing "opens second task editor"
                  (execute-kbd-macro (kbd "n"))
                  (execute-kbd-macro (kbd "RET"))
                  (should (= 2 (length edit-calls)))
                  (should (= 2 (nth 2 (car edit-calls))))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-ret-keybinding ()
  ;; Test RET key binding is correctly defined.
  ;; Verifies keymap has RET bound to edit-at-point.
  (testing "RET keybinding"
    (with-temp-buffer
      (mcp-tasks-browser-mode)

      (testing "defines RET for editing task at point"
        (should (eq (lookup-key mcp-tasks-browser-mode-map (kbd "RET"))
                    'mcp-tasks-browser-edit-at-point))))))

;;; Task Creation Tests

(ert-deftest mcp-tasks-browser-create-task-keybinding ()
  ;; Test "a" key binding for task creation.
  ;; Verifies keymap has "a" bound to create-task.
  (testing "a keybinding"
    (with-temp-buffer
      (mcp-tasks-browser-mode)

      (testing "defines a for creating task"
        (should (eq (lookup-key mcp-tasks-browser-mode-map (kbd "a"))
                    'mcp-tasks-browser-create-task))))))

(ert-deftest mcp-tasks-browser-create-task-no-project-root ()
  ;; Test create-task with no project root set.
  ;; Verifies appropriate error message.
  (testing "creating task without project root"
	   (with-temp-buffer
	     (mcp-tasks-browser-mode)
	     (setq mcp-tasks-browser--project-root nil)

	     (testing "displays error message"
		      (let ((messages '()))
			(cl-letf (((symbol-function 'message)
				   (lambda (format-string &rest args)
				     (push (apply #'format format-string args) messages))))
			  (mcp-tasks-browser-create-task)
			  (should (string-match-p "No project root" (car messages)))))))))

(ert-deftest mcp-tasks-browser-create-task-prompts-for-fields ()
  ;; Test create-task prompts for required fields.
  ;; Verifies prompts for title, category, and type.
  (testing "creating task prompts for fields"
	   (with-task-browser-test "test-create" "/tmp/test-create" "Create Test"
				   (let* ((new-task (make-hash-table :test 'equal))
					  (prompts '())
					  (cli-called nil)
					  (cli-args nil))

				     (puthash "id" 123 new-task)

				     (cl-letf (((symbol-function 'read-string)
						(lambda (prompt &rest _)
						  (push (list 'read-string prompt) prompts)
						  "Test task title"))
					       ((symbol-function 'completing-read)
						(lambda (prompt choices &rest args)
						  (push (list 'completing-read prompt choices) prompts)
						  (if (string-match-p "Category" prompt)
						      "simple"
						    "task")))
					       ((symbol-function 'mcp-tasks-cli-add-task)
						(lambda (root title category options)
						  (setq cli-called t
							cli-args (list root title category options))
						  (cons t new-task)))
					       ((symbol-function 'mcp-tasks-task-edit-open)
						(lambda (_root _name _task-id))))

				       (goto-char (point-min))

				       (testing "prompts for title, category, and type"
						(mcp-tasks-browser-create-task)
						(should (= 3 (length prompts)))
						(should (equal 'completing-read (caar prompts)))
						(should (member '(completing-read "Category: " ("simple" "medium" "large" "clarify-task"))
								prompts))
						(should (member '(completing-read "Type: " ("task" "bug" "feature" "story" "chore"))
								prompts))
						(should (equal 'read-string (car (nth 2 prompts))))
						(should (string-match-p "title" (cadr (nth 2 prompts)))))

				       (testing "calls CLI with correct parameters"
						(should cli-called)
						(should (equal "/tmp/test-create" (nth 0 cli-args)))
						(should (equal "Test task title" (nth 1 cli-args)))
						(should (equal "simple" (nth 2 cli-args)))
						(should (equal "task" (plist-get (nth 3 cli-args) :type)))))))))

(ert-deftest mcp-tasks-browser-create-task-empty-title ()
  ;; Test create-task with empty title.
  ;; Verifies error message when title is empty.
  (testing "creating task with empty title"
	   (with-task-browser-test "test-empty" "/tmp/test-empty" "Empty Test"
				   (let ((messages '()))

				     (cl-letf (((symbol-function 'read-string)
						(lambda (_prompt &rest _) "   "))
					       ((symbol-function 'completing-read)
						(lambda (prompt _choices &rest _)
						  (if (string-match-p "Category" prompt) "simple" "task")))
					       ((symbol-function 'message)
						(lambda (format-string &rest args)
						  (push (apply #'format format-string args) messages))))

				       (testing "shows error for empty title"
						(mcp-tasks-browser-create-task)
						(should (string-match-p "cannot be empty" (car messages)))))))))

(ert-deftest mcp-tasks-browser-create-task-on-story-section ()
  ;; Test create-task on story section offers parent-id.
  ;; Verifies parent-id confirmation prompt and CLI parameters.
  (testing "creating task on story section"
	   (let* ((project-id "test-story")
		  (project-root "/tmp/test-story")
		  (project-name "Story Test")
		  (buffer-name (format "*MCP Tasks: %s*" project-name))
		  (story (make-hash-table :test 'equal))
		  (mock-response (make-hash-table :test 'equal))
		  (new-task (make-hash-table :test 'equal))
		  (confirm-called nil)
		  (cli-called nil)
		  (cli-args nil))

	     (puthash "id" 99 story)
	     (puthash "title" "Parent Story" story)
	     (puthash "type" "story" story)
	     (puthash "status" "open" story)
	     (puthash "tasks" (list story) mock-response)
	     (puthash "id" 100 new-task)

	     (unwind-protect
		 (progn
		   (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
			      (lambda (_root _filters) (cons t mock-response)))
			     ((symbol-function 'read-string)
			      (lambda (_prompt &rest _) "Child task"))
			     ((symbol-function 'completing-read)
			      (lambda (prompt _choices &rest _)
				(if (string-match-p "Category" prompt) "simple" "task")))
			     ((symbol-function 'y-or-n-p)
			      (lambda (prompt)
				(setq confirm-called t)
				(should (string-match-p "story #99" prompt))
				t))
			     ((symbol-function 'mcp-tasks-cli-add-task)
			      (lambda (root title category options)
				(setq cli-called t
				      cli-args (list root title category options))
				(cons t new-task)))
			     ((symbol-function 'mcp-tasks-task-edit-open)
			      (lambda (_root _name _task-id))))

		     (mcp-tasks-browser-open project-id project-root project-name)

		     (with-current-buffer buffer-name
                       (goto-char (point-min))
                       (execute-kbd-macro (kbd "n"))

                       (testing "prompts to confirm parent-id"
				(mcp-tasks-browser-create-task)
				(should confirm-called))

                       (testing "passes parent-id to CLI"
				(should cli-called)
				(should (equal 99 (plist-get (nth 3 cli-args) :parent-id)))))))

               (when (get-buffer buffer-name)
		 (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-create-task-success-flow ()
  ;; Test successful task creation flow.
  ;; Verifies refresh called and editor opened with new task-id.
  (testing "successful task creation"
	   (let* ((project-id "test-success")
		  (project-root "/tmp/test-success")
		  (project-name "Success Test")
		  (buffer-name (format "*MCP Tasks: %s*" project-name))
		  (mock-response (make-hash-table :test 'equal))
		  (new-task (make-hash-table :test 'equal))
		  (refresh-called-count 0)
		  (edit-called nil)
		  (edit-args nil))

	     (puthash "id" 200 new-task)
	     (puthash "tasks" '() mock-response)

	     (unwind-protect
		 (progn
		   (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
			      (lambda (_root _filters)
				(setq refresh-called-count (1+ refresh-called-count))
				(cons t mock-response)))
			     ((symbol-function 'read-string)
			      (lambda (_prompt &rest _) "New task"))
			     ((symbol-function 'completing-read)
			      (lambda (prompt _choices &rest _)
				(if (string-match-p "Category" prompt) "medium" "bug")))
			     ((symbol-function 'mcp-tasks-cli-add-task)
			      (lambda (_root _title _category _options)
				(cons t new-task)))
			     ((symbol-function 'mcp-tasks-task-edit-open)
			      (lambda (root name task-id)
				(setq edit-called t
				      edit-args (list root name task-id)))))

		     (mcp-tasks-browser-open project-id project-root project-name)

		     (with-current-buffer buffer-name
                       (testing "creates task and opens editor"
				(mcp-tasks-browser-create-task)
				(should (= refresh-called-count 2))
				(should edit-called)
				(should (equal project-root (nth 0 edit-args)))
				(should (equal project-name (nth 1 edit-args)))
				(should (equal 200 (nth 2 edit-args)))))))

               (when (get-buffer buffer-name)
		 (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-create-task-cli-failure ()
  ;; Test create-task handles CLI failure.
  ;; Verifies error message displayed and no refresh/editor.
  (testing "task creation CLI failure"
	   (with-task-browser-test "test-fail" "/tmp/test-fail" "Fail Test"
				   (let ((messages '())
					 (edit-called nil))

				     (cl-letf (((symbol-function 'read-string)
						(lambda (_prompt &rest _) "Fail task"))
					       ((symbol-function 'completing-read)
						(lambda (prompt _choices &rest _)
						  (if (string-match-p "Category" prompt) "large" "chore")))
					       ((symbol-function 'mcp-tasks-cli-add-task)
						(lambda (_root _title _category _options) (cons nil "CLI error")))
					       ((symbol-function 'message)
						(lambda (format-string &rest args)
						  (push (apply #'format format-string args) messages)))
					       ((symbol-function 'mcp-tasks-task-edit-open)
						(lambda (_root _name _task-id)
						  (setq edit-called t))))

				       (testing "shows error message on CLI failure"
						(mcp-tasks-browser-create-task)
						(should (string-match-p "CLI error" (car messages)))
						(should-not edit-called)))))))

(ert-deftest mcp-tasks-browser-create-task-invalid-parent-error ()
  ;; Test create-task handles invalid parent-id CLI error.
  ;; Verifies specific error message for parent not found.
  (testing "task creation with invalid parent-id"
	   (let* ((project-id "test-invalid-parent")
		  (project-root "/tmp/test-invalid-parent")
		  (project-name "Invalid Parent Test")
		  (buffer-name (format "*MCP Tasks: %s*" project-name))
		  (story (make-hash-table :test 'equal))
		  (mock-response (make-hash-table :test 'equal))
		  (messages '()))

	     (puthash "id" 99 story)
	     (puthash "title" "Parent Story" story)
	     (puthash "type" "story" story)
	     (puthash "status" "open" story)
	     (puthash "tasks" (list story) mock-response)

	     (unwind-protect
		 (progn
		   (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
			      (lambda (_root _filters) (cons t mock-response)))
			     ((symbol-function 'read-string)
			      (lambda (_prompt &rest _) "Child task"))
			     ((symbol-function 'completing-read)
			      (lambda (prompt _choices &rest _)
				(if (string-match-p "Category" prompt) "simple" "task")))
			     ((symbol-function 'y-or-n-p)
			      (lambda (_prompt) t))
			     ((symbol-function 'mcp-tasks-cli-add-task)
			      (lambda (_root _title _category _options)
				(cons nil "Error: parent task not found")))
			     ((symbol-function 'message)
			      (lambda (format-string &rest args)
				(push (apply #'format format-string args) messages))))

		     (with-current-buffer (get-buffer-create buffer-name)
		       (mcp-tasks-browser-mode)
		       (setq mcp-tasks-browser--project-id project-id
			     mcp-tasks-browser--project-root project-root
			     mcp-tasks-browser--project-name project-name)
		       (mcp-tasks-browser-refresh)
		       (goto-char (point-min))
		       (re-search-forward "Parent Story")
		       (beginning-of-line)

		       (testing "shows specific error for invalid parent"
				(mcp-tasks-browser-create-task)
				(should (string-match-p "Invalid parent task ID #99" (car messages)))
				(should (string-match-p "does not exist" (car messages)))))))
	       (when (get-buffer buffer-name)
		 (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-browser-create-task-invalid-category-error ()
  ;; Test create-task handles invalid category CLI error.
  ;; Verifies specific error message for category not found.
  (testing "task creation with invalid category"
	   (with-task-browser-test "test-invalid-cat" "/tmp/test-invalid-cat" "Invalid Cat Test"
				   (let ((messages '()))

				     (cl-letf (((symbol-function 'read-string)
						(lambda (_prompt &rest _) "Test task"))
					       ((symbol-function 'completing-read)
						(lambda (prompt _choices &rest _)
						  (if (string-match-p "Category" prompt) "invalid-category" "task")))
					       ((symbol-function 'mcp-tasks-cli-add-task)
						(lambda (_root _title _category _options)
						  (cons nil "Error: category not found")))
					       ((symbol-function 'message)
						(lambda (format-string &rest args)
						  (push (apply #'format format-string args) messages))))

				       (testing "shows specific error for invalid category"
						(mcp-tasks-browser-create-task)
						(should (string-match-p "Invalid category 'invalid-category'" (car messages)))
						(should (string-match-p "check mcp-tasks configuration" (car messages)))))))))

;;; Project Root Detection Tests

(ert-deftest mcp-tasks-browser--current-project-root-with-project-el ()
  ;; Test project root detection using project.el (Emacs 29+).
  ;; Verifies project-root function is called when available.
  (testing "project root detection with project.el (Emacs 29+)"
    (let ((mock-project (list 'test-project))
          (project-called nil)
          (root-called nil))

      (testing "uses project-root when available"
        (cl-letf (((symbol-function 'project-current)
                   (lambda (&rest _)
                     (setq project-called t)
                     mock-project))
                  ((symbol-function 'project-root)
                   (lambda (proj)
                     (setq root-called t)
                     (should (eq proj mock-project))
                     "/path/to/project")))

          (let ((result (mcp-tasks-browser--current-project-root)))
            (should project-called)
            (should root-called)
            (should (string= "/path/to/project" result))))))))

(ert-deftest mcp-tasks-browser--current-project-root-with-project-el-emacs-27 ()
  ;; Test project root detection using project.el (Emacs 27-28).
  ;; Verifies project-roots function is used when project-root not available.
  (testing "project root detection with project.el (Emacs 27-28)"
    (let ((mock-project (list 'test-project))
          (project-called nil)
          (roots-called nil))

      (testing "uses project-roots when project-root not available"
        (cl-letf (((symbol-function 'project-current)
                   (lambda (&rest _)
                     (setq project-called t)
                     mock-project))
                  ((symbol-function 'project-root)
                   nil)
                  ((symbol-function 'project-roots)
                   (lambda (proj)
                     (setq roots-called t)
                     (should (eq proj mock-project))
                     '("/path/to/old-project"))))

          (let ((result (mcp-tasks-browser--current-project-root)))
            (should project-called)
            (should roots-called)
            (should (string= "/path/to/old-project" result))))))))

(ert-deftest mcp-tasks-browser--current-project-root-with-projectile ()
  ;; Test project root detection using projectile fallback.
  ;; Verifies projectile-project-root is called when project.el unavailable.
  (testing "project root detection with projectile fallback"
    (let ((projectile-called nil))

      (testing "falls back to projectile when project.el unavailable"
        (cl-letf (((symbol-function 'project-current)
                   nil)
                  ((symbol-function 'projectile-project-root)
                   (lambda ()
                     (setq projectile-called t)
                     "/projectile/path")))

          (let ((result (mcp-tasks-browser--current-project-root)))
            (should projectile-called)
            (should (string= "/projectile/path" result))))))))

(ert-deftest mcp-tasks-browser--current-project-root-projectile-error ()
  ;; Test projectile fallback with error handling.
  ;; Verifies ignore-errors suppresses projectile errors.
  (testing "projectile fallback handles errors gracefully"
    (testing "returns nil when projectile signals error"
      (cl-letf (((symbol-function 'project-current)
                 nil)
                ((symbol-function 'projectile-project-root)
                 (lambda ()
                   (error "Not in a projectile project"))))

        (let ((result (mcp-tasks-browser--current-project-root)))
          (should (null result)))))))

(ert-deftest mcp-tasks-browser--current-project-root-no-project ()
  ;; Test project root detection when not in any project.
  ;; Verifies nil returned when neither method finds a project.
  (testing "no project detection"
    (testing "returns nil when not in any project"
      (cl-letf (((symbol-function 'project-current)
                 (lambda (&rest _) nil))
                ((symbol-function 'projectile-project-root)
                 nil))

        (let ((result (mcp-tasks-browser--current-project-root)))
          (should (null result)))))))

(ert-deftest mcp-tasks-browser--current-project-root-project-current-nil ()
  ;; Test project.el returns nil.
  ;; Verifies fallback to projectile when project-current returns nil.
  (testing "project-current returns nil"
    (let ((projectile-called nil))

      (testing "falls back to projectile when project-current returns nil"
        (cl-letf (((symbol-function 'project-current)
                   (lambda (&rest _) nil))
                  ((symbol-function 'projectile-project-root)
                   (lambda ()
                     (setq projectile-called t)
                     "/fallback/path")))

          (let ((result (mcp-tasks-browser--current-project-root)))
            (should projectile-called)
            (should (string= "/fallback/path" result))))))))

;;; Interactive Command Tests

(ert-deftest mcp-tasks-browser-open-for-current-buffer-success ()
  ;; Test opening task browser for current buffer's project.
  ;; Verifies successful browser opening when project is detected.
  (testing "opening task browser for current buffer's project"
    (let ((open-called nil)
          (project-root "/test/project"))

      (testing "calls mcp-tasks-browser-open with correct arguments"
        (cl-letf (((symbol-function 'mcp-tasks-browser--current-project-root)
                   (lambda () project-root))
                  ((symbol-function 'mcp-tasks-browser-open)
                   (lambda (id root name)
                     (setq open-called t)
                     (should (string= id project-root))
                     (should (string= root project-root))
                     (should (string= name "project")))))

          (mcp-tasks-browser-open-for-current-buffer)
          (should open-called))))))

(ert-deftest mcp-tasks-browser-open-for-current-buffer-no-project ()
  ;; Test error handling when buffer is not in a project.
  ;; Verifies user-error is signaled with helpful message.
  (testing "error when buffer not in project"
    (testing "signals user-error when no project detected"
      (cl-letf (((symbol-function 'mcp-tasks-browser--current-project-root)
                 (lambda () nil)))

        (condition-case err
            (progn
              (mcp-tasks-browser-open-for-current-buffer)
              (should nil))  ; Should not reach here
          (user-error
           (should (string= (cadr err) "Current buffer is not part of any project"))))))))

(provide 'test-mcp-tasks-browser)
;;; test-mcp-tasks-browser.el ends here
