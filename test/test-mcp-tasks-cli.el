;;; test-mcp-tasks-cli.el --- Tests for mcp-tasks CLI wrapper -*- lexical-binding: t; -*-

(require 'ert)
(require 'mcp-tasks-custom)
(require 'mcp-tasks-cli)

;; Ensure defcustom variables use dynamic binding in tests
(defvar mcp-tasks-command)

;;; Base CLI Call Tests

(ert-deftest mcp-tasks-cli-handles-missing-executable ()
  ;; Test graceful handling when mcp-tasks is not installed.
  (let ((executable-find-orig (symbol-function 'executable-find))
        (mcp-tasks-command "mcp-tasks"))
    (unwind-protect
        (progn
          (fset 'executable-find (lambda (_cmd) nil))
          (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t))
                 (result (mcp-tasks-cli--call temp-dir "list" '())))
            (should-not (car result))
            (delete-directory temp-dir t)))
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-handles-nil-project-root ()
  ;; Test that nil project-root returns error.
  (let ((result (mcp-tasks-cli--call nil "list" '())))
    (should-not (car result))))

(ert-deftest mcp-tasks-cli-handles-nonexistent-project-root ()
  ;; Test that nonexistent directory returns error.
  (let ((result (mcp-tasks-cli--call "/nonexistent/path" "list" '())))
    (should-not (car result))))

(ert-deftest mcp-tasks-cli-parses-valid-json ()
  ;; Test successful parsing of valid EDN output.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process)))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest _args)
                  (with-current-buffer (car buffer)
                    (insert "{:tasks [{:id 1 :title \"Test\"}] :metadata {}}"))
                  0))
          (let ((result (mcp-tasks-cli--call temp-dir "list" '())))
            (should (car result))
            (should (hash-table-p (cdr result)))
            (should (gethash "tasks" (cdr result)))
            (should (gethash "metadata" (cdr result))))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-handles-malformed-json ()
  ;; Test that malformed JSON returns nil.
  (let ((executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (mcp-tasks-command "mcp-tasks"))
    (unwind-protect
        (progn
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest _args)
                  (with-current-buffer (car buffer)
                    (insert "{\"tasks\": [invalid"))
                  0))
          (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
            (unwind-protect
                (let ((result (mcp-tasks-cli--call temp-dir "list" '())))
                  (should-not (car result)))
              (delete-directory temp-dir t))))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-handles-cli-failure ()
  ;; Test that non-zero exit code returns nil.
  (let ((executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (mcp-tasks-command "mcp-tasks"))
    (unwind-protect
        (progn
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile _buffer _display &rest _args)
                  1))  ;; Exit code 1
          (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
            (unwind-protect
                (let ((result (mcp-tasks-cli--call temp-dir "list" '())))
                  (should-not (car result)))
              (delete-directory temp-dir t))))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-handles-empty-output ()
  ;; Test that empty output returns success with nil data.
  (let ((executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (mcp-tasks-command "mcp-tasks"))
    (unwind-protect
        (progn
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile _buffer _display &rest _args)
                  0))  ;; Success but no output
          (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
            (unwind-protect
                (let ((result (mcp-tasks-cli--call temp-dir "list" '())))
                  (should (car result))     ;; Success flag should be t
                  (should-not (cdr result))) ;; Data should be nil
              (delete-directory temp-dir t))))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

;;; select-tasks Tests

(ert-deftest mcp-tasks-cli-select-tasks-no-filters ()
  ;; Test select-tasks with no filters.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{:tasks [] :metadata {}}"))
                  0))
          (let ((result (mcp-tasks-cli-select-tasks temp-dir)))
            (should result)
            ;; Verify arguments: should only have list and --format edn
            (should (member "list" captured-args))
            (should (member "--format" captured-args))
            (should (member "edn" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-select-tasks-with-task-id ()
  ;; Test select-tasks with task-id filter.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{:tasks [{:id 42}] :metadata {}}"))
                  0))
          (let ((result (mcp-tasks-cli-select-tasks temp-dir '(:task-id 42))))
            (should result)
            (should (member "--task-id" captured-args))
            (should (member "42" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-select-tasks-with-multiple-filters ()
  ;; Test select-tasks with multiple filters.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{:tasks [] :metadata {}}"))
                  0))
          (let ((result (mcp-tasks-cli-select-tasks
                        temp-dir
                        '(:parent-id 10 :status "open" :type "task" :limit 5))))
            (should result)
            (should (member "--parent-id" captured-args))
            (should (member "10" captured-args))
            (should (member "--status" captured-args))
            (should (member "open" captured-args))
            (should (member "--type" captured-args))
            (should (member "task" captured-args))
            (should (member "--limit" captured-args))
            (should (member "5" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-select-tasks-with-blocked-true ()
  ;; Test select-tasks with blocked=true filter.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{:tasks [] :metadata {}}"))
                  0))
          (let ((result (mcp-tasks-cli-select-tasks temp-dir '(:blocked t))))
            (should result)
            (should (member "--blocked" captured-args))
            (should (member "true" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-select-tasks-with-blocked-false ()
  ;; Test select-tasks with blocked=false filter.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{:tasks [] :metadata {}}"))
                  0))
          (let ((result (mcp-tasks-cli-select-tasks temp-dir '(:blocked nil))))
            (should result)
            (should (member "--blocked" captured-args))
            (should (member "false" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-select-tasks-with-unique-and-title-pattern ()
  ;; Test select-tasks with unique and title-pattern filters.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{:tasks [] :metadata {}}"))
                  0))
          (let ((result (mcp-tasks-cli-select-tasks
                        temp-dir
                        '(:unique t :title-pattern "test.*"))))
            (should result)
            (should (member "--unique" captured-args))
            (should (member "true" captured-args))
            (should (member "--title-pattern" captured-args))
            (should (member "test.*" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

;;; update-task Tests

(ert-deftest mcp-tasks-cli-update-task-single-field ()
  ;; Test update-task with single field.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"success\": true}"))
                  0))
          (let ((result (mcp-tasks-cli-update-task
                        temp-dir
                        42
                        '(:title "New Title"))))
            (should result)
            (should (member "--task-id" captured-args))
            (should (member "42" captured-args))
            (should (member "--title" captured-args))
            (should (member "New Title" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-update-task-multiple-fields ()
  ;; Test update-task with multiple fields.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"success\": true}"))
                  0))
          (let ((result (mcp-tasks-cli-update-task
                        temp-dir
                        42
                        '(:title "New Title"
                          :description "New desc"
                          :status "closed"
                          :type "bug"))))
            (should result)
            (should (member "--task-id" captured-args))
            (should (member "42" captured-args))
            (should (member "--title" captured-args))
            (should (member "New Title" captured-args))
            (should (member "--description" captured-args))
            (should (member "New desc" captured-args))
            (should (member "--status" captured-args))
            (should (member "closed" captured-args))
            (should (member "--type" captured-args))
            (should (member "bug" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-update-task-nil-parent-id ()
  ;; Test update-task with nil parent-id (removal).
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"success\": true}"))
                  0))
          (let ((result (mcp-tasks-cli-update-task
                        temp-dir
                        42
                        '(:parent-id nil))))
            (should result)
            (should (member "--parent-id" captured-args))
            (should (member "null" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-update-task-with-parent-id ()
  ;; Test update-task with numeric parent-id.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"success\": true}"))
                  0))
          (let ((result (mcp-tasks-cli-update-task
                        temp-dir
                        42
                        '(:parent-id 10))))
            (should result)
            (should (member "--parent-id" captured-args))
            (should (member "10" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-update-task-with-meta ()
  ;; Test update-task with meta field as hash table.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t))
               (meta-table (make-hash-table :test 'equal)))
          (puthash "priority" "high" meta-table)
          (puthash "refined" "true" meta-table)
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"success\": true}"))
                  0))
          (let ((result (mcp-tasks-cli-update-task
                        temp-dir
                        42
                        (list :meta meta-table))))
            (should result)
            (should (member "--meta" captured-args))
            (let ((meta-arg (cadr (member "--meta" captured-args))))
              (should (stringp meta-arg))
              (should (string-match-p "priority" meta-arg))
              (should (string-match-p "high" meta-arg))))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-update-task-with-relations ()
  ;; Test update-task with relations field as list.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t))
               (relations (list
                          (list (cons "id" 1)
                                (cons "relates-to" 50)
                                (cons "as-type" "blocked-by"))
                          (list (cons "id" 2)
                                (cons "relates-to" 51)
                                (cons "as-type" "related")))))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"success\": true}"))
                  0))
          (let ((result (mcp-tasks-cli-update-task
                        temp-dir
                        42
                        (list :relations relations))))
            (should result)
            (should (member "--relations" captured-args))
            (let ((relations-arg (cadr (member "--relations" captured-args))))
              (should (stringp relations-arg))
              (should (string-match-p "blocked-by" relations-arg))
              (should (string-match-p "related" relations-arg))))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-update-task-with-nil-meta ()
  ;; Test update-task with nil meta to clear field.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"success\": true}"))
                  0))
          (let ((result (mcp-tasks-cli-update-task
                        temp-dir
                        42
                        '(:meta nil))))
            (should result)
            (should (member "--meta" captured-args))
            (should (equal "null" (cadr (member "--meta" captured-args)))))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-update-task-with-nil-relations ()
  ;; Test update-task with nil relations to clear field.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"success\": true}"))
                  0))
          (let ((result (mcp-tasks-cli-update-task
                        temp-dir
                        42
                        '(:relations nil))))
            (should result)
            (should (member "--relations" captured-args))
            (should (equal "null" (cadr (member "--relations" captured-args)))))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

;;; add-task Tests

(ert-deftest mcp-tasks-cli-add-task-minimal ()
  ;; Test add-task with only required fields.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"task-id\": 43}"))
                  0))
          (let ((result (mcp-tasks-cli-add-task
                        temp-dir
                        "New Task"
                        "medium")))
            (should result)
            (should (member "--title" captured-args))
            (should (member "New Task" captured-args))
            (should (member "--category" captured-args))
            (should (member "medium" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-add-task-with-all-options ()
  ;; Test add-task with all optional fields.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"task-id\": 43}"))
                  0))
          (let ((result (mcp-tasks-cli-add-task
                        temp-dir
                        "New Task"
                        "medium"
                        '(:description "Task desc"
                          :design "Design notes"
                          :type "feature"
                          :parent-id 10))))
            (should result)
            (should (member "--title" captured-args))
            (should (member "New Task" captured-args))
            (should (member "--category" captured-args))
            (should (member "medium" captured-args))
            (should (member "--description" captured-args))
            (should (member "Task desc" captured-args))
            (should (member "--design" captured-args))
            (should (member "Design notes" captured-args))
            (should (member "--type" captured-args))
            (should (member "feature" captured-args))
            (should (member "--parent-id" captured-args))
            (should (member "10" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-add-task-with-prepend ()
  ;; Test add-task with prepend option.
  (let ((mcp-tasks-command "mcp-tasks")
        (executable-find-orig (symbol-function 'executable-find))
        (call-process-orig (symbol-function 'call-process))
        (captured-args nil))
    (unwind-protect
        (let* ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
          (fset 'executable-find (lambda (_cmd) "/usr/bin/mcp-tasks"))
          (fset 'call-process
                (lambda (_program _infile buffer _display &rest args)
                  (setq captured-args args)
                  (with-current-buffer (car buffer)
                    (insert "{\"task-id\": 43}"))
                  0))
          (let ((result (mcp-tasks-cli-add-task
                        temp-dir
                        "New Task"
                        "medium"
                        '(:prepend t))))
            (should result)
            (should (member "--prepend" captured-args))
            (should (member "true" captured-args)))
          (delete-directory temp-dir t))
      (fset 'call-process call-process-orig)
      (fset 'executable-find executable-find-orig))))

(ert-deftest mcp-tasks-cli-add-task-nil-project-root ()
  ;; Test that add-task with nil project-root returns error.
  (let ((result (mcp-tasks-cli-add-task nil "Title" "category")))
    (should-not (car result))))

(ert-deftest mcp-tasks-cli-add-task-nil-title ()
  ;; Test that add-task with nil title returns error.
  (let ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
    (unwind-protect
        (let ((result (mcp-tasks-cli-add-task temp-dir nil "category")))
          (should-not (car result)))
      (delete-directory temp-dir t))))

(ert-deftest mcp-tasks-cli-add-task-nil-category ()
  ;; Test that add-task with nil category returns error.
  (let ((temp-dir (make-temp-file "mcp-tasks-test-" t)))
    (unwind-protect
        (let ((result (mcp-tasks-cli-add-task temp-dir "Title" nil)))
          (should-not (car result)))
      (delete-directory temp-dir t))))

(provide 'test-mcp-tasks-cli)
;;; test-mcp-tasks-cli.el ends here
