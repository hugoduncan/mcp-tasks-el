;;; test-mcp-tasks-task-edit.el --- Tests for mcp-tasks-task-edit -*- lexical-binding: t; -*-

(require 'ert)
(require 'mcp-tasks-task-edit)

;;; Test Helper Macros

(defmacro testing (_description &rest body)
  "Execute BODY, ignoring DESCRIPTION.
This macro provides compatibility with Clojure-style testing forms."
  `(progn ,@body))

;;; Mode Setup Tests

(ert-deftest mcp-tasks-task-edit-mode-setup ()
  ;; Test mode is correctly initialized with proper parent and settings.
  ;; Verifies mode name and keymap setup.
  (testing "mode setup"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)

      (testing "sets mode name"
        (should (string= mode-name "MCP Task Edit"))))))

(ert-deftest mcp-tasks-task-edit-mode-keymap ()
  ;; Test mode keymap has required key bindings.
  ;; Verifies C-c C-c, C-c C-k, g, and q bindings are correctly defined.
  (testing "mode keymap"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)

      (testing "defines C-c C-c for save"
        (should (eq (lookup-key mcp-tasks-task-edit-mode-map (kbd "C-c C-c"))
                    'mcp-tasks-task-edit-save)))

      (testing "defines C-c C-k for cancel"
        (should (eq (lookup-key mcp-tasks-task-edit-mode-map (kbd "C-c C-k"))
                    'mcp-tasks-task-edit-cancel)))

      (testing "g is not bound to refresh"
        (should-not (eq (lookup-key mcp-tasks-task-edit-mode-map (kbd "g"))
                        'mcp-tasks-task-edit-refresh)))

      (testing "defines C-c g for refresh"
        (should (eq (lookup-key mcp-tasks-task-edit-mode-map (kbd "C-c g"))
                    'mcp-tasks-task-edit-refresh)))

      (testing "defines q for cancel"
        (should (eq (lookup-key mcp-tasks-task-edit-mode-map (kbd "q"))
                    'mcp-tasks-task-edit-cancel))))))

(ert-deftest mcp-tasks-task-edit-mode-keymap-inherits-from-widget-keymap ()
  ;; Test mode keymap inherits from widget-keymap to get TAB/S-TAB navigation.
  ;; Verifies widget-keymap is set as parent.
  (testing "keymap inheritance"
    (testing "inherits from widget-keymap"
      (should (eq (keymap-parent mcp-tasks-task-edit-mode-map)
                  widget-keymap)))))

(ert-deftest mcp-tasks-task-edit-mode-widget-keymap-has-tab-navigation ()
  ;; Test widget-keymap provides TAB and S-TAB bindings.
  ;; Verifies navigation bindings are present via inheritance.
  (testing "widget keymap navigation"
    (testing "TAB bound to widget-forward"
      (should (eq (lookup-key widget-keymap (kbd "TAB"))
                  'widget-forward)))

    (testing "S-TAB bound to widget-backward"
      (let ((shift-tab-binding (lookup-key widget-keymap (kbd "<backtab>"))))
        (should (eq shift-tab-binding 'widget-backward))))))

(ert-deftest mcp-tasks-task-edit-mode-ret-binding ()
  ;; Test RET key binding from widget-keymap.
  ;; Verifies RET is bound via widget-keymap inheritance.
  (testing "RET binding"
    (testing "bound to widget-button-press"
      (should (eq (lookup-key widget-keymap (kbd "RET"))
                  'widget-button-press)))))

;;; Form Rendering Tests

(ert-deftest mcp-tasks-task-edit-render-form-basic ()
  ;; Test basic form rendering creates buffer with task data.
  ;; Verifies buffer contains task ID, title, and description text.
  (testing "rendering basic form"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 42 task)
        (puthash "title" "Test Task" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Test description" task)
        (puthash "design" "Test design notes" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "displays task ID"
          (goto-char (point-min))
          (should (search-forward "Task #42" nil t)))

        (testing "displays title"
          (goto-char (point-min))
          (should (search-forward "Test Task" nil t)))

        (testing "displays description"
          (goto-char (point-min))
          (should (search-forward "Test description" nil t)))

        (testing "displays design"
          (goto-char (point-min))
          (should (search-forward "Test design notes" nil t)))))))

(ert-deftest mcp-tasks-task-edit-render-form-widgets ()
  ;; Test form rendering creates widgets for editable fields.
  ;; Verifies widgets stored in buffer-local alist.
  (testing "form creates widgets"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Widget Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Test description" task)
        (puthash "design" "Test design" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "creates widgets alist"
          (should mcp-tasks-task-edit--widgets)
          (should (listp mcp-tasks-task-edit--widgets)))

        (testing "creates title widget"
          (let ((title-widget (cdr (assoc "title" mcp-tasks-task-edit--widgets))))
            (should title-widget)
            (should (string= "Widget Test" (widget-value title-widget)))))

        (testing "creates type widget"
          (let ((type-widget (cdr (assoc "type" mcp-tasks-task-edit--widgets))))
            (should type-widget)
            (should (string= "task" (widget-value type-widget)))))

        (testing "creates status widget"
          (let ((status-widget (cdr (assoc "status" mcp-tasks-task-edit--widgets))))
            (should status-widget)
            (should (string= "open" (widget-value status-widget)))))

        (testing "creates description widget"
          (let ((desc-widget (cdr (assoc "description" mcp-tasks-task-edit--widgets))))
            (should desc-widget)
            (should (string= "Test description" (widget-value desc-widget)))))

        (testing "creates design widget"
          (let ((design-widget (cdr (assoc "design" mcp-tasks-task-edit--widgets))))
            (should design-widget)
            (should (string= "Test design" (widget-value design-widget)))))))))

(ert-deftest mcp-tasks-task-edit-render-form-menu-choice-widgets ()
  ;; Test form rendering creates menu-choice widgets for dropdowns.
  ;; Verifies type, status, and category widgets are menu-choice type.
  (testing "form creates menu-choice widgets"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Menu Test" task)
        (puthash "type" "bug" task)
        (puthash "status" "blocked" task)
        (puthash "category" "medium" task)
        (puthash "description" "Test" task)
        (puthash "design" "" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "type widget is menu-choice"
          (let ((type-widget (cdr (assoc "type" mcp-tasks-task-edit--widgets))))
            (should (eq (widget-type type-widget) 'menu-choice))
            (should (string= "bug" (widget-value type-widget)))))

        (testing "status widget is menu-choice"
          (let ((status-widget (cdr (assoc "status" mcp-tasks-task-edit--widgets))))
            (should (eq (widget-type status-widget) 'menu-choice))
            (should (string= "blocked" (widget-value status-widget)))))

        (testing "category widget is menu-choice"
          (let ((category-widget (cdr (assoc "category" mcp-tasks-task-edit--widgets))))
            (should (eq (widget-type category-widget) 'menu-choice))
            (should (string= "medium" (widget-value category-widget)))))))))

(ert-deftest mcp-tasks-task-edit-render-form-editable-field-widgets ()
  ;; Test form rendering creates editable-field widgets for text inputs.
  ;; Verifies title, description, and design widgets are editable-field or text type.
  (testing "form creates editable-field widgets"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Field Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Multiline\ntext" task)
        (puthash "design" "Design\nnotes" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "title widget is editable-field"
          (let ((title-widget (cdr (assoc "title" mcp-tasks-task-edit--widgets))))
            (should (eq (widget-type title-widget) 'editable-field))))

        (testing "description widget is text"
          (let ((desc-widget (cdr (assoc "description" mcp-tasks-task-edit--widgets))))
            (should (eq (widget-type desc-widget) 'text))
            (should (string= "Multiline\ntext" (widget-value desc-widget)))))

        (testing "design widget is text"
          (let ((design-widget (cdr (assoc "design" mcp-tasks-task-edit--widgets))))
            (should (eq (widget-type design-widget) 'text))
            (should (string= "Design\nnotes" (widget-value design-widget)))))))))

(ert-deftest mcp-tasks-task-edit-render-form-relations-display ()
  ;; Test form rendering displays relations in read-only format.
  ;; Verifies relations shown with [ID] type format or "none" if empty.
  (testing "form displays relations"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)

      (testing "shows none when no relations"
        (let ((task (make-hash-table :test 'equal)))
          (puthash "id" 1 task)
          (puthash "title" "No Relations" task)
          (puthash "type" "task" task)
          (puthash "status" "open" task)
          (puthash "category" "simple" task)
          (puthash "description" "" task)
          (puthash "design" "" task)
          (puthash "relations" (vector) task)

          (mcp-tasks-task-edit--render-form task)

          (goto-char (point-min))
          (should (search-forward "Relations: none" nil t))))

      (testing "shows relations in [ID] type format"
        (let ((task (make-hash-table :test 'equal))
              (rel1 (make-hash-table :test 'equal))
              (rel2 (make-hash-table :test 'equal)))
          (puthash "id" 2 task)
          (puthash "title" "Has Relations" task)
          (puthash "type" "task" task)
          (puthash "status" "open" task)
          (puthash "category" "simple" task)
          (puthash "description" "" task)
          (puthash "design" "" task)

          (puthash "id" 1 rel1)
          (puthash "as-type" "blocked-by" rel1)
          (puthash "relates-to" 10 rel1)

          (puthash "id" 2 rel2)
          (puthash "as-type" "related" rel2)
          (puthash "relates-to" 20 rel2)

          (puthash "relations" (vector rel1 rel2) task)

          (mcp-tasks-task-edit--render-form task)

          (goto-char (point-min))
          (should (search-forward "[1] blocked-by task #10" nil t))
          (goto-char (point-min))
          (should (search-forward "[2] related task #20" nil t)))))))

(ert-deftest mcp-tasks-task-edit-render-form-meta-display ()
  ;; Test form rendering displays meta fields in read-only format.
  ;; Verifies meta shown as key-value pairs or "none" if empty.
  (testing "form displays meta"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)

      (testing "shows none when no meta"
        (let ((task (make-hash-table :test 'equal)))
          (puthash "id" 1 task)
          (puthash "title" "No Meta" task)
          (puthash "type" "task" task)
          (puthash "status" "open" task)
          (puthash "category" "simple" task)
          (puthash "description" "" task)
          (puthash "design" "" task)
          (puthash "meta" (make-hash-table :test 'equal) task)

          (mcp-tasks-task-edit--render-form task)

          (goto-char (point-min))
          (should (search-forward "Meta: none" nil t))))

      (testing "shows meta as key-value pairs"
        (let ((task (make-hash-table :test 'equal))
              (meta (make-hash-table :test 'equal)))
          (puthash "id" 2 task)
          (puthash "title" "Has Meta" task)
          (puthash "type" "task" task)
          (puthash "status" "open" task)
          (puthash "category" "simple" task)
          (puthash "description" "" task)
          (puthash "design" "" task)

          (puthash ":key1" "value1" meta)
          (puthash ":key2" "value2" meta)
          (puthash "meta" meta task)

          (mcp-tasks-task-edit--render-form task)

          (goto-char (point-min))
          (should (search-forward ":key1 value1" nil t))
          (goto-char (point-min))
          (should (search-forward ":key2 value2" nil t)))))))

;;; Buffer Open Tests

(ert-deftest mcp-tasks-task-edit-open ()
  ;; Test opening task editor buffer creates and configures buffer.
  ;; Verifies buffer name format, mode, and buffer-local variables.
  (testing "opening task editor"
    (let* ((project-root "/tmp/test")
           (project-name "Test Project")
           (task-id 42)
           (buffer-name (format "*Task Edit [%s]: #%d*" project-name task-id))
           (mock-task (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal)))

      (puthash "id" task-id mock-task)
      (puthash "title" "Test Task" mock-task)
      (puthash "type" "task" mock-task)
      (puthash "status" "open" mock-task)
      (puthash "category" "simple" mock-task)
      (puthash "description" "Test description" mock-task)
      (puthash "design" "" mock-task)
      (puthash "tasks" (list mock-task) mock-response)

      (unwind-protect
          (progn
            ;; Mock the CLI call
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response))))

              (mcp-tasks-task-edit-open project-root project-name task-id)

              (testing "creates buffer with correct name"
                (should (get-buffer buffer-name)))

              (with-current-buffer buffer-name
                (testing "sets mode to mcp-tasks-task-edit-mode"
                  (should (eq major-mode 'mcp-tasks-task-edit-mode)))

                (testing "sets project-root buffer-local variable"
                  (should (string= mcp-tasks-task-edit--project-root project-root)))

                (testing "sets task-id buffer-local variable"
                  (should (= mcp-tasks-task-edit--task-id task-id)))

                (testing "displays task content"
                  (should (string-match-p "Test Task" (buffer-string)))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

;;; Cancel Operation Tests

(ert-deftest mcp-tasks-task-edit-cancel ()
  ;; Test cancel command closes buffer and window.
  ;; Verifies kill-buffer-and-window behavior.
  (testing "canceling task edit"
    (let* ((project-root "/tmp/test-cancel")
           (project-name "Test Project")
           (task-id 42)
           (buffer-name (format "*Task Edit [%s]: #%d*" project-name task-id))
           (mock-task (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal))
           (kill-buffer-called nil))

      (puthash "id" task-id mock-task)
      (puthash "title" "Test Task" mock-task)
      (puthash "type" "task" mock-task)
      (puthash "status" "open" mock-task)
      (puthash "category" "simple" mock-task)
      (puthash "description" "Test" mock-task)
      (puthash "design" "" mock-task)
      (puthash "tasks" (list mock-task) mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response)))
                      ((symbol-function 'kill-buffer-and-window)
                       (lambda ()
                         (setq kill-buffer-called t)
                         (kill-buffer (current-buffer)))))

              (mcp-tasks-task-edit-open project-root project-name task-id)

              (with-current-buffer buffer-name
                (mcp-tasks-task-edit-cancel))

              (testing "calls kill-buffer-and-window"
                (should kill-buffer-called))

              (testing "buffer is killed"
                (should-not (get-buffer buffer-name)))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

;;; Refresh Operation Tests

(ert-deftest mcp-tasks-task-edit-refresh-with-no-project-root ()
  ;; Test refresh command when project root is not set.
  ;; Verifies appropriate message displayed.
  (testing "refreshing without project root"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (setq mcp-tasks-task-edit--project-root nil)

      (testing "displays error message"
        (let ((messages '()))
          (cl-letf (((symbol-function 'message)
                     (lambda (format-string &rest args)
                       (push (apply #'format format-string args) messages))))
            (mcp-tasks-task-edit-refresh)
            (should (string-match-p "No project root" (car messages)))))))))

(ert-deftest mcp-tasks-task-edit-refresh-calls-cli ()
  ;; Test refresh command invokes CLI and renders task form.
  ;; Verifies CLI called with correct parameters and form updated.
  (testing "refreshing task editor"
    (let* ((project-root "/tmp/test-refresh")
           (project-name "Test Project")
           (task-id 42)
           (buffer-name (format "*Task Edit [%s]: #%d*" project-name task-id))
           (mock-task (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal))
           (cli-called nil)
           (cli-args nil))

      ;; Setup mock task data
      (puthash "id" task-id mock-task)
      (puthash "title" "Test Task" mock-task)
      (puthash "type" "task" mock-task)
      (puthash "status" "open" mock-task)
      (puthash "category" "simple" mock-task)
      (puthash "description" "Test description" mock-task)
      (puthash "design" "" mock-task)
      (puthash "tasks" (list mock-task) mock-response)

      (unwind-protect
          (progn
            ;; Mock the CLI call
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (root filters)
                         (setq cli-called t
                               cli-args (list root filters))
                         (cons t mock-response))))

              (mcp-tasks-task-edit-open project-root project-name task-id)

              (with-current-buffer buffer-name
                (testing "CLI invoked with correct parameters"
                  (should cli-called)
                  (should (equal project-root (car cli-args)))
                  (should (plist-get (cadr cli-args) :task-id)))

                (testing "buffer contains task data"
                  (should (string-match-p "Test Task" (buffer-string))))

                (testing "refresh updates buffer"
                  (setq cli-called nil)
                  (mcp-tasks-task-edit-refresh)
                  (should cli-called)
                  (should (string-match-p "Test Task" (buffer-string)))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-task-edit-refresh-task-not-found ()
  ;; Test refresh command when task is deleted and no longer exists.
  ;; Verifies buffer is closed and appropriate message displayed.
  (testing "refreshing with deleted task"
    (let* ((project-root "/tmp/test-refresh-not-found")
           (task-id 42)
           (messages '())
           (buffer-killed nil)
           (empty-response (make-hash-table :test 'equal)))

      ;; Setup empty response (task not found)
      (puthash "tasks" nil empty-response)

      (unwind-protect
          (with-temp-buffer
            (mcp-tasks-task-edit-mode)
            (setq mcp-tasks-task-edit--project-root project-root
                  mcp-tasks-task-edit--task-id task-id)

            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t empty-response)))
                      ((symbol-function 'message)
                       (lambda (format-string &rest args)
                         (push (apply #'format format-string args) messages)))
                      ((symbol-function 'kill-buffer-and-window)
                       (lambda ()
                         (setq buffer-killed t)
                         (kill-buffer (current-buffer)))))

              (mcp-tasks-task-edit-refresh)

              (testing "closes buffer when task not found"
                (should buffer-killed))

              (testing "displays helpful message"
                (should (cl-some (lambda (msg)
                                   (and (string-match-p "Task #42 not found" msg)
                                        (string-match-p "deleted" msg)
                                        (string-match-p "close this buffer" msg)))
                                 messages)))))

        nil))))

;;; Save Operation Tests

(ert-deftest mcp-tasks-task-edit-save-with-no-project-root ()
  ;; Test save command when project root is not set.
  ;; Verifies appropriate message displayed.
  (testing "saving without project root"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (setq mcp-tasks-task-edit--project-root nil)

      (testing "displays error message"
        (let ((messages '()))
          (cl-letf (((symbol-function 'message)
                     (lambda (format-string &rest args)
                       (push (apply #'format format-string args) messages))))
            (mcp-tasks-task-edit-save)
            (should (string-match-p "No project root" (car messages)))))))))

(ert-deftest mcp-tasks-task-edit-save-validation-error ()
  ;; Test save command with validation errors.
  ;; Verifies validation errors are displayed to user.
  (testing "saving with invalid data"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (setq mcp-tasks-task-edit--project-root "/tmp/test")
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 42 task)
        (puthash "title" "" task) ;; Invalid - empty title
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "" task)
        (puthash "design" "" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "does not call CLI with invalid data"
          (let ((cli-called nil)
                (messages '()))
            (cl-letf (((symbol-function 'mcp-tasks-cli-update-task)
                       (lambda (&rest _args)
                         (setq cli-called t)
                         (cons t nil)))
                      ((symbol-function 'message)
                       (lambda (format-string &rest args)
                         (push (apply #'format format-string args) messages))))
              (mcp-tasks-task-edit-save)
              (should-not cli-called)
              (should (cl-some (lambda (msg)
                                 (string-match-p "Validation error:" msg))
                               messages)))))))))

(ert-deftest mcp-tasks-task-edit-save-calls-cli ()
  ;; Test save command invokes CLI with correct parameters.
  ;; Verifies field values extracted from widgets and passed to CLI.
  (testing "saving task"
    (let* ((project-root "/tmp/test-save")
           (project-name "Test Project")
           (task-id 42)
           (buffer-name (format "*Task Edit [%s]: #%d*" project-name task-id))
           (mock-task (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal))
           (cli-called nil)
           (cli-args nil))

      (puthash "id" task-id mock-task)
      (puthash "title" "Original Title" mock-task)
      (puthash "type" "task" mock-task)
      (puthash "status" "open" mock-task)
      (puthash "category" "simple" mock-task)
      (puthash "description" "Original description" mock-task)
      (puthash "design" "Original design" mock-task)
      (puthash "tasks" (list mock-task) mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response)))
                      ((symbol-function 'mcp-tasks-cli-update-task)
                       (lambda (root task-id plist)
                         (setq cli-called t
                               cli-args (list root task-id plist))
                         (cons t nil))))

              (mcp-tasks-task-edit-open project-root project-name task-id)

              (with-current-buffer buffer-name
                ;; Modify widget values
                (let ((title-widget (cdr (assoc "title" mcp-tasks-task-edit--widgets)))
                      (desc-widget (cdr (assoc "description" mcp-tasks-task-edit--widgets))))
                  (widget-value-set title-widget "Modified Title")
                  (widget-value-set desc-widget "Modified description"))

                (mcp-tasks-task-edit-save)

                (testing "CLI called with correct project root"
                  (should cli-called)
                  (should (equal project-root (nth 0 cli-args))))

                (testing "CLI called with correct task ID"
                  (should (= task-id (nth 1 cli-args))))

                (testing "CLI called with modified title"
                  (let ((plist (nth 2 cli-args)))
                    (should (string= "Modified Title" (plist-get plist :title)))))

                (testing "CLI called with modified description"
                  (let ((plist (nth 2 cli-args)))
                    (should (string= "Modified description" (plist-get plist :description))))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

(ert-deftest mcp-tasks-task-edit-save-refreshes-after-success ()
  ;; Test save command refreshes buffer after successful save.
  ;; Verifies refresh called to show updated data from file.
  (testing "save refreshes buffer on success"
    (let* ((project-root "/tmp/test-save-refresh")
           (project-name "Test Project")
           (task-id 42)
           (buffer-name (format "*Task Edit [%s]: #%d*" project-name task-id))
           (mock-task (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal))
           (refresh-called nil))

      (puthash "id" task-id mock-task)
      (puthash "title" "Test Task" mock-task)
      (puthash "type" "task" mock-task)
      (puthash "status" "open" mock-task)
      (puthash "category" "simple" mock-task)
      (puthash "description" "Test" mock-task)
      (puthash "design" "" mock-task)
      (puthash "tasks" (list mock-task) mock-response)

      (unwind-protect
          (progn
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (_root _filters) (cons t mock-response)))
                      ((symbol-function 'mcp-tasks-cli-update-task)
                       (lambda (_root _task-id _plist) (cons t nil)))
                      ((symbol-function 'mcp-tasks-task-edit-refresh)
                       (lambda ()
                         (setq refresh-called t))))

              (mcp-tasks-task-edit-open project-root project-name task-id)

              (with-current-buffer buffer-name
                (mcp-tasks-task-edit-save)

                (testing "refresh called after successful save"
                  (should refresh-called)))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

;;; Field Value Extraction Tests

(ert-deftest mcp-tasks-task-edit-extract-field-values ()
  ;; Test extracting field values from widgets.
  ;; Verifies all widget values can be retrieved.
  (testing "extracting field values"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test Task" task)
        (puthash "type" "bug" task)
        (puthash "status" "blocked" task)
        (puthash "category" "medium" task)
        (puthash "description" "Test description" task)
        (puthash "design" "Test design" task)

        (mcp-tasks-task-edit--render-form task)

        (let ((values (mcp-tasks-task-edit--extract-field-values)))

          (testing "extracts title"
            (should (string= "Test Task" (plist-get values :title))))

          (testing "extracts type"
            (should (string= "bug" (plist-get values :type))))

          (testing "extracts status"
            (should (string= "blocked" (plist-get values :status))))

          (testing "extracts category"
            (should (string= "medium" (plist-get values :category))))

          (testing "extracts description"
            (should (string= "Test description" (plist-get values :description))))

          (testing "extracts design"
            (should (string= "Test design" (plist-get values :design)))))))))

;;; Field Validation Tests

(ert-deftest mcp-tasks-task-edit-validate-field-values ()
  ;; Test field validation logic.
  ;; Verifies validation catches empty required fields and invalid values.
  (testing "validating field values"
    (testing "rejects empty title"
      (let ((values '(:title ""
                      :type "task"
                      :status "open"
                      :category "simple")))
        (should (mcp-tasks-task-edit--validate-field-values values))))

    (testing "rejects whitespace-only title"
      (let ((values '(:title "   "
                      :type "task"
                      :status "open"
                      :category "simple")))
        (should (mcp-tasks-task-edit--validate-field-values values))))

    (testing "accepts valid title"
      (let ((values '(:title "Valid Title"
                      :type "task"
                      :status "open"
                      :category "simple")))
        (should-not (mcp-tasks-task-edit--validate-field-values values))))))

;;; Widget Storage Tests

(ert-deftest mcp-tasks-task-edit-widget-storage-initialized ()
  ;; Test widget storage is initialized as buffer-local variable.
  ;; Verifies widgets alist exists after rendering.
  (testing "widget storage initialization"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "" task)
        (puthash "design" "" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "widgets variable is buffer-local"
          (should (local-variable-p 'mcp-tasks-task-edit--widgets)))

        (testing "widgets is an alist"
          (should (listp mcp-tasks-task-edit--widgets)))

        (testing "widgets contains entries"
          (should (> (length mcp-tasks-task-edit--widgets) 0)))))))

(ert-deftest mcp-tasks-task-edit-widget-creation-editable-field ()
  ;; Test creation of editable-field widgets.
  ;; Verifies title field creates correct widget type with proper value.
  (testing "editable-field widget creation"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "My Task Title" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "" task)
        (puthash "design" "" task)

        (mcp-tasks-task-edit--render-form task)

        (let ((title-widget (cdr (assoc "title" mcp-tasks-task-edit--widgets))))
          (testing "creates title widget"
            (should title-widget))

          (testing "title widget has correct type"
            (should (eq (widget-type title-widget) 'editable-field)))

          (testing "title widget has correct value"
            (should (string= "My Task Title" (widget-value title-widget)))))))))

(ert-deftest mcp-tasks-task-edit-widget-creation-menu-choice ()
  ;; Test creation of menu-choice widgets.
  ;; Verifies type/status/category fields create correct widget type with proper values.
  (testing "menu-choice widget creation"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test" task)
        (puthash "type" "feature" task)
        (puthash "status" "blocked" task)
        (puthash "category" "large" task)
        (puthash "description" "" task)
        (puthash "design" "" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "creates type widget"
          (let ((type-widget (cdr (assoc "type" mcp-tasks-task-edit--widgets))))
            (should type-widget)
            (should (eq (widget-type type-widget) 'menu-choice))
            (should (string= "feature" (widget-value type-widget)))))

        (testing "creates status widget"
          (let ((status-widget (cdr (assoc "status" mcp-tasks-task-edit--widgets))))
            (should status-widget)
            (should (eq (widget-type status-widget) 'menu-choice))
            (should (string= "blocked" (widget-value status-widget)))))

        (testing "creates category widget"
          (let ((category-widget (cdr (assoc "category" mcp-tasks-task-edit--widgets))))
            (should category-widget)
            (should (eq (widget-type category-widget) 'menu-choice))
            (should (string= "large" (widget-value category-widget)))))))))

(ert-deftest mcp-tasks-task-edit-widget-creation-text ()
  ;; Test creation of text widgets for multi-line fields.
  ;; Verifies description/design fields create correct widget type with proper values.
  (testing "text widget creation"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Line 1\nLine 2\nLine 3" task)
        (puthash "design" "Design\nnotes" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "creates description widget"
          (let ((desc-widget (cdr (assoc "description" mcp-tasks-task-edit--widgets))))
            (should desc-widget)
            (should (eq (widget-type desc-widget) 'text))
            (should (string= "Line 1\nLine 2\nLine 3" (widget-value desc-widget)))))

        (testing "creates design widget"
          (let ((design-widget (cdr (assoc "design" mcp-tasks-task-edit--widgets))))
            (should design-widget)
            (should (eq (widget-type design-widget) 'text))
            (should (string= "Design\nnotes" (widget-value design-widget)))))))))

(ert-deftest mcp-tasks-task-edit-widget-value-extraction ()
  ;; Test extracting values from widgets.
  ;; Verifies widget-value returns correct data for all widget types.
  (testing "widget value extraction"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Original" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Original desc" task)
        (puthash "design" "Original design" task)

        (mcp-tasks-task-edit--render-form task)

        ;; Modify widget values
        (widget-value-set (cdr (assoc "title" mcp-tasks-task-edit--widgets)) "Modified")
        (widget-value-set (cdr (assoc "type" mcp-tasks-task-edit--widgets)) "bug")
        (widget-value-set (cdr (assoc "description" mcp-tasks-task-edit--widgets)) "Modified desc")

        (testing "extracts modified title"
          (should (string= "Modified"
                           (widget-value (cdr (assoc "title" mcp-tasks-task-edit--widgets))))))

        (testing "extracts modified type"
          (should (string= "bug"
                           (widget-value (cdr (assoc "type" mcp-tasks-task-edit--widgets))))))

        (testing "extracts modified description"
          (should (string= "Modified desc"
                           (widget-value (cdr (assoc "description" mcp-tasks-task-edit--widgets))))))

        (testing "extracts unmodified design"
          (should (string= "Original design"
                           (widget-value (cdr (assoc "design" mcp-tasks-task-edit--widgets))))))))))

;;; Buffer Read-Only State Tests

(ert-deftest mcp-tasks-task-edit-buffer-read-only-state ()
  ;; Test buffer read-only state management.
  ;; Widgets require writable buffer, so buffer-read-only remains nil.
  (testing "buffer read-only state"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "" task)
        (puthash "design" "" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "buffer remains writable for widgets"
          (should-not buffer-read-only))

        (testing "widgets are editable"
          (let ((title-widget (cdr (assoc "title" mcp-tasks-task-edit--widgets))))
            (should-not (condition-case err
                            (progn
                              (widget-value-set title-widget "New Value")
                              nil)
                          (error t)))))))))

;;; Widget Keymap Inheritance Tests

(ert-deftest mcp-tasks-task-edit-widget-keymap-inheritance ()
  ;; Test mode keymap inherits from widget-keymap.
  ;; Verifies TAB/S-TAB navigation available through inheritance.
  (testing "widget keymap inheritance"
    (testing "mode keymap parent is widget-keymap"
      (should (eq (keymap-parent mcp-tasks-task-edit-mode-map)
                  widget-keymap)))

    (testing "TAB key available through inheritance"
      (let ((tab-binding (lookup-key mcp-tasks-task-edit-mode-map (kbd "TAB"))))
        ;; TAB should resolve to widget-forward via parent keymap
        (should (or (eq tab-binding 'widget-forward)
                    ;; Or it might be inherited (nil means check parent)
                    (null tab-binding)))))

    (testing "mode-specific bindings override inherited bindings"
      ;; C-c C-c should be our save command, not inherited
      (should (eq (lookup-key mcp-tasks-task-edit-mode-map (kbd "C-c C-c"))
                  'mcp-tasks-task-edit-save)))))

;;; Widget Navigation Tests

(ert-deftest mcp-tasks-task-edit-widget-navigation-tab-forward ()
  ;; Test TAB key navigates forward through widgets.
  ;; Verifies widget-forward moves cursor to next editable field.
  (testing "widget navigation with TAB"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Desc" task)
        (puthash "design" "Design" task)

        (mcp-tasks-task-edit--render-form task)

        ;; Start at beginning
        (goto-char (point-min))

        (testing "can navigate to title field"
          (widget-forward 1)
          (let ((field (car (mcp-tasks-task-edit--widget-at-point))))
            (should (string= "title" field))))

        (testing "can navigate to type field"
          (widget-forward 1)
          (let ((field (car (mcp-tasks-task-edit--widget-at-point))))
            (should (string= "type" field))))

        (testing "can navigate to status field"
          (widget-forward 1)
          (let ((field (car (mcp-tasks-task-edit--widget-at-point))))
            (should (string= "status" field))))))))

(ert-deftest mcp-tasks-task-edit-widget-navigation-tab-backward ()
  ;; Test S-TAB key navigates backward through widgets.
  ;; Verifies widget-backward moves cursor to previous editable field.
  (testing "widget navigation with S-TAB"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Desc" task)
        (puthash "design" "Design" task)

        (mcp-tasks-task-edit--render-form task)

        ;; Move to a middle field
        (goto-char (point-min))
        (widget-forward 3)  ; Move to status

        (testing "can navigate backward to type"
          (widget-backward 1)
          (let ((field (car (mcp-tasks-task-edit--widget-at-point))))
            (should (string= "type" field))))

        (testing "can navigate backward to title"
          (widget-backward 1)
          (let ((field (car (mcp-tasks-task-edit--widget-at-point))))
            (should (string= "title" field))))))))

(ert-deftest mcp-tasks-task-edit-widget-navigation-cycle ()
  ;; Test navigation cycles through all widgets.
  ;; Verifies can reach all editable fields via repeated widget-forward.
  (testing "widget navigation cycles"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Desc" task)
        (puthash "design" "Design" task)

        (mcp-tasks-task-edit--render-form task)

        (goto-char (point-min))

        (testing "visits all fields in order"
          (let ((fields '()))
            ;; Navigate forward collecting field names
            (dotimes (_ 6)
              (widget-forward 1)
              (let ((field (car (mcp-tasks-task-edit--widget-at-point))))
                (when field (push field fields))))
            ;; Should have visited title, type, status, category, description, design
            (should (member "title" fields))
            (should (member "type" fields))
            (should (member "status" fields))
            (should (member "category" fields))
            (should (member "description" fields))
            (should (member "design" fields))))))))

;;; Widget-at-Point Tests

(ert-deftest mcp-tasks-task-edit-widget-at-point ()
  ;; Test mcp-tasks-task-edit--widget-at-point helper function.
  ;; Verifies returns correct (field-name . widget) pair at cursor position.
  (testing "widget-at-point detection"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test Task" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Description text" task)
        (puthash "design" "Design text" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "returns nil when not on widget"
          (goto-char (point-min))
          (should-not (mcp-tasks-task-edit--widget-at-point)))

        (testing "returns title widget when on title"
          (mcp-tasks-task-edit--restore-focus-to-field "title")
          (let ((result (mcp-tasks-task-edit--widget-at-point)))
            (should result)
            (should (string= "title" (car result)))
            (should (eq 'editable-field (widget-type (cdr result))))))

        (testing "returns description widget when on description"
          (mcp-tasks-task-edit--restore-focus-to-field "description")
          (let ((result (mcp-tasks-task-edit--widget-at-point)))
            (should result)
            (should (string= "description" (car result)))
            (should (eq 'text (widget-type (cdr result))))))))))

(ert-deftest mcp-tasks-task-edit-restore-focus-to-field ()
  ;; Test mcp-tasks-task-edit--restore-focus-to-field helper function.
  ;; Verifies cursor moves to correct field widget.
  (testing "restore focus to field"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Test" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "Desc" task)
        (puthash "design" "Design" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "moves to title field"
          (goto-char (point-max))
          (mcp-tasks-task-edit--restore-focus-to-field "title")
          (let ((field (car (mcp-tasks-task-edit--widget-at-point))))
            (should (string= "title" field))))

        (testing "moves to description field"
          (goto-char (point-min))
          (mcp-tasks-task-edit--restore-focus-to-field "description")
          (let ((field (car (mcp-tasks-task-edit--widget-at-point))))
            (should (string= "description" field))))

        (testing "handles non-existent field gracefully"
          (let ((initial-point (point)))
            (mcp-tasks-task-edit--restore-focus-to-field "nonexistent")
            ;; Point should not have moved
            (should (= initial-point (point)))))))))

(ert-deftest mcp-tasks-task-edit-refresh-preserves-focus ()
  ;; Test refresh preserves focus to same field after re-rendering form.
  ;; Verifies cursor returns to same field name after refresh.
  (testing "refresh preserves field focus"
    (let* ((project-root "/tmp/test-refresh-focus")
           (project-name "Test Project")
           (task-id 42)
           (buffer-name (format "*Task Edit [%s]: #%d*" project-name task-id))
           (mock-task (make-hash-table :test 'equal))
           (mock-response (make-hash-table :test 'equal)))

      ;; Setup mock task data
      (puthash "id" task-id mock-task)
      (puthash "title" "Test Task" mock-task)
      (puthash "type" "task" mock-task)
      (puthash "status" "open" mock-task)
      (puthash "category" "simple" mock-task)
      (puthash "description" "Test description" mock-task)
      (puthash "design" "" mock-task)
      (puthash "tasks" (list mock-task) mock-response)

      (unwind-protect
          (progn
            ;; Mock the CLI call
            (cl-letf (((symbol-function 'mcp-tasks-cli-select-tasks)
                       (lambda (root filters)
                         (cons t mock-response))))

              (mcp-tasks-task-edit-open project-root project-name task-id)

              (with-current-buffer buffer-name
                (testing "preserves focus on description field after refresh"
                  ;; Move to description field
                  (mcp-tasks-task-edit--restore-focus-to-field "description")
                  (let ((field-before (car (mcp-tasks-task-edit--widget-at-point))))
                    (should (string= "description" field-before))
                    ;; Refresh
                    (mcp-tasks-task-edit-refresh)
                    ;; Verify still on description field
                    (let ((field-after (car (mcp-tasks-task-edit--widget-at-point))))
                      (should (string= "description" field-after)))))

                (testing "preserves focus on type field after refresh"
                  ;; Move to type field
                  (mcp-tasks-task-edit--restore-focus-to-field "type")
                  (let ((field-before (car (mcp-tasks-task-edit--widget-at-point))))
                    (should (string= "type" field-before))
                    ;; Refresh
                    (mcp-tasks-task-edit-refresh)
                    ;; Verify still on type field
                    (let ((field-after (car (mcp-tasks-task-edit--widget-at-point))))
                      (should (string= "type" field-after))))))))

        (when (get-buffer buffer-name)
          (kill-buffer buffer-name))))))

;;; Widget Validation Tests

(ert-deftest mcp-tasks-task-edit-widget-validation-empty-title ()
  ;; Test widget :validate property catches empty title.
  ;; Verifies widget-level validation returns error for empty value.
  (testing "widget validation for empty title"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Initial Title" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)

        (mcp-tasks-task-edit--render-form task)

        (let ((title-widget (cdr (assoc "title" mcp-tasks-task-edit--widgets))))
          (testing "widget has validate property"
            (should title-widget)
            (should (widget-get title-widget :validate)))

          (testing "validation fails for empty string"
            (widget-value-set title-widget "")
            (should (widget-apply title-widget :validate)))

          (testing "validation fails for whitespace only"
            (widget-value-set title-widget "   ")
            (should (widget-apply title-widget :validate)))

          (testing "validation passes for non-empty value"
            (widget-value-set title-widget "Valid Title")
            (should-not (widget-apply title-widget :validate))))))))

(ert-deftest mcp-tasks-task-edit-widget-validation-integration ()
  ;; Test validation integrates with save operation.
  ;; Verifies save command still uses validate-field-values for comprehensive checks.
  (testing "validation integration with save"
    (with-temp-buffer
      (mcp-tasks-task-edit-mode)
      (setq mcp-tasks-task-edit--project-root "/tmp/test")
      (let ((task (make-hash-table :test 'equal)))
        (puthash "id" 1 task)
        (puthash "title" "Valid" task)
        (puthash "type" "task" task)
        (puthash "status" "open" task)
        (puthash "category" "simple" task)
        (puthash "description" "" task)
        (puthash "design" "" task)

        (mcp-tasks-task-edit--render-form task)

        (testing "save validates before calling CLI"
          (let ((cli-called nil)
                (messages '()))
            (cl-letf (((symbol-function 'mcp-tasks-cli-update-task)
                       (lambda (&rest _args)
                         (setq cli-called t)
                         (cons t nil)))
                      ((symbol-function 'message)
                       (lambda (format-string &rest args)
                         (push (apply #'format format-string args) messages))))

              ;; Set invalid value
              (widget-value-set (cdr (assoc "title" mcp-tasks-task-edit--widgets)) "")

              (mcp-tasks-task-edit-save)

              (should-not cli-called)
              (should (cl-some (lambda (msg)
                                 (string-match-p "Validation error:" msg))
                               messages)))))))))

;;; provide
(provide 'test-mcp-tasks-task-edit)

;;; test-mcp-tasks-task-edit.el ends here
