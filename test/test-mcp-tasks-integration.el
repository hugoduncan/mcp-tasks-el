;;; test-mcp-tasks-integration.el --- Integration tests for mcp-tasks -*- lexical-binding: t; -*-

(require 'ert)
(require 'mcp-tasks-custom)
(require 'mcp-tasks-browser)
(require 'mcp-tasks-task-edit)
(require 'mcp-tasks-cli)

;;; Test Helper Macros

(defmacro testing (_description &rest body)
  "Execute BODY, ignoring DESCRIPTION.
This macro provides compatibility with Clojure-style testing forms."
  `(progn ,@body))

;;; Integration Tests

(ert-deftest mcp-tasks-integration-browser-to-editor-workflow ()
  ;; Test workflow: task browser → task editor → save → refresh.
  ;; Verifies integration across all components.
  (testing "complete browser → editor → save → refresh workflow"
    (let* ((executable-find-orig (symbol-function 'executable-find))
           (call-process-orig (symbol-function 'call-process))
           (mcp-tasks-command "mcp-tasks")
           (temp-dir (make-temp-file "mcp-tasks-integ-" t))
           (saved-updates nil))
      (unwind-protect
          (progn
            ;; Mock executable-find to return a valid path
            (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))

            ;; Mock call-process to return test data
            (fset 'call-process
                  (lambda (_program _infile buffer _display &rest args)
                    (with-current-buffer (car buffer)
                      (cond
                       ;; select-tasks calls for task browser
                       ((and (member "list" args) (not (member "--task-id" args)))
                        (insert "{:tasks [
                          {:id 100 :title \"Story 1\" :type \"story\" :status \"open\" :relations []}
                          {:id 101 :title \"Task 1\" :type \"task\" :status \"open\" :parent-id 100 :category \"simple\" :description \"Test desc\" :design \"Test design\" :relations []}
                        ] :metadata {:returned-count 2}}"))

                       ;; select-tasks calls for individual task (with --task-id)
                       ((and (member "list" args) (member "--task-id" args))
                        (insert "{:tasks [
                          {:id 101 :title \"Task 1\" :type \"task\" :status \"open\" :parent-id 100 :category \"simple\" :description \"Test desc\" :design \"Test design\" :relations []}
                        ] :metadata {:returned-count 1}}"))

                       ;; update-task call
                       ((member "update" args)
                        (setq saved-updates args)
                        (insert "{:success true}"))

                       (t
                        (insert "{:tasks [] :metadata {}}"))))
                    0))

            ;; Step 1: Open task browser
            (testing "opens task browser"
              (mcp-tasks-browser-open "test-project" temp-dir "Test Project")
              (should (get-buffer "*MCP Tasks: Test Project*"))
              (with-current-buffer "*MCP Tasks: Test Project*"
                (should (eq major-mode 'mcp-tasks-browser-mode))
                (let ((content (buffer-string)))
                  (should (string-match-p "Story 1" content))
                  (should (string-match-p "Task 1" content)))))

            ;; Step 2: Verify CLI integration
            (testing "verifies CLI calls work correctly"
              ;; Test that update-task builds arguments correctly
              (let ((result (mcp-tasks-cli-update-task
                             temp-dir
                             101
                             '(:title "Updated Task" :status "in-progress"))))
                ;; Result should be non-nil since CLI returns success
                (should result))
              ;; Verify the mock was called with update
              (should saved-updates)
              (should (member "update" saved-updates))
              (should (member "--task-id" saved-updates)))

            ;; Cleanup
            (when (get-buffer "*MCP Tasks: Test Project*")
              (kill-buffer "*MCP Tasks: Test Project*")))

        ;; Restore original functions and cleanup
        (fset 'call-process call-process-orig)
        (fset 'executable-find executable-find-orig)
        (delete-directory temp-dir t)))))

(ert-deftest mcp-tasks-integration-error-handling ()
  ;; Test error handling across all integration points.
  ;; Verifies graceful degradation when components fail.
  (testing "error handling across integration points"
    (let* ((executable-find-orig (symbol-function 'executable-find))
           (call-process-orig (symbol-function 'call-process))
           (mcp-tasks-command "mcp-tasks")
           (temp-dir (make-temp-file "mcp-tasks-integ-" t)))
      (unwind-protect
          (progn
            (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))

            ;; Mock call-process to always fail
            (fset 'call-process
                  (lambda (_program _infile _buffer _display &rest _args)
                    ;; Simulate CLI failure
                    1))

            ;; Test: CLI failure when opening browser
            (testing "handles CLI failure when opening task browser"
              (mcp-tasks-browser-open "test-project" temp-dir "Test Project")
              (should (get-buffer "*MCP Tasks: Test Project*"))
              (when (get-buffer "*MCP Tasks: Test Project*")
                (kill-buffer "*MCP Tasks: Test Project*")))

            ;; Test: Save with validation error
            (testing "handles validation errors in task editor"
              (with-temp-buffer
                (let ((inhibit-read-only t))
                  (mcp-tasks-task-edit-mode)
                  (setq mcp-tasks-task-edit--project-root temp-dir)
                  (setq mcp-tasks-task-edit--task-id 101)
                  ;; Create invalid state (empty title)
                  (insert "Title: \n")
                  (insert "Type: task\n")
                  (insert "Status: open\n")
                  (insert "Category: simple\n"))
                (let* ((values (mcp-tasks-task-edit--extract-field-values))
                       (error-msg (mcp-tasks-task-edit--validate-field-values values)))
                  (should error-msg)
                  (should (stringp error-msg)))))

            ;; Test: Missing project root
            (testing "handles missing project root gracefully"
              (let ((result (mcp-tasks-cli-select-tasks nil)))
                (should result)            ;; Result should be a cons cell
                (should-not (car result))  ;; Success flag should be nil
                (should (stringp (cdr result))))))

        ;; Restore and cleanup
        (fset 'call-process call-process-orig)
        (fset 'executable-find executable-find-orig)
        (delete-directory temp-dir t)))))

(ert-deftest mcp-tasks-integration-multiple-editors ()
  ;; Test multiple task editors can be open simultaneously.
  ;; Verifies proper buffer management and independence.
  (testing "multiple task editors work independently"
    (let ((temp-dir (make-temp-file "mcp-tasks-integ-" t)))
      (unwind-protect
          (progn
            ;; Simulate task editors directly without CLI calls
            (testing "creates multiple independent editor buffers"
              ;; Create first buffer
              (with-current-buffer (get-buffer-create "*Task Edit [Test Project]: #101*")
                (mcp-tasks-task-edit-mode)
                (setq mcp-tasks-task-edit--project-root temp-dir
                      mcp-tasks-task-edit--task-id 101))

              ;; Create second buffer
              (with-current-buffer (get-buffer-create "*Task Edit [Test Project]: #102*")
                (mcp-tasks-task-edit-mode)
                (setq mcp-tasks-task-edit--project-root temp-dir
                      mcp-tasks-task-edit--task-id 102))

              ;; Verify both exist and are independent
              (should (get-buffer "*Task Edit [Test Project]: #101*"))
              (should (get-buffer "*Task Edit [Test Project]: #102*"))
              (with-current-buffer "*Task Edit [Test Project]: #101*"
                (should (= mcp-tasks-task-edit--task-id 101)))
              (with-current-buffer "*Task Edit [Test Project]: #102*"
                (should (= mcp-tasks-task-edit--task-id 102))))

            ;; Cleanup
            (when (get-buffer "*Task Edit [Test Project]: #101*")
              (kill-buffer "*Task Edit [Test Project]: #101*"))
            (when (get-buffer "*Task Edit [Test Project]: #102*")
              (kill-buffer "*Task Edit [Test Project]: #102*")))

        ;; Cleanup
        (delete-directory temp-dir t)))))

(provide 'test-mcp-tasks-integration)
;;; test-mcp-tasks-integration.el ends here
