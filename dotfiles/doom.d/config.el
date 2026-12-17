;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-

;; ---------------------------------------------------------------------------
;; Secrets
;; ---------------------------------------------------------------------------
;; Keep API keys in encrypted auth-source, not in this file.
(defun my/auth-source-secret (host)
  "Look up the password for HOST via auth-source."
  (auth-source-pick-first-password :host host))

;; ---------------------------------------------------------------------------
;; Core editor behavior
;; ---------------------------------------------------------------------------
(setq-default evil-escape-key-sequence "jk")
(setq evil-respect-visual-line-mode t)
(setq mouse-wheel-scroll-amount '(1 ((shift) . 1) ((control) . nil)))
(setq mouse-wheel-progressive-speed nil)
;; Use the built-in handler tested with native Wayland.  Doom's smooth-scroll
;; module replaces it with ultra-scroll, which disables built-in momentum.
(use-package! pixel-scroll
  :hook ((doom-first-input doom-first-file) . pixel-scroll-precision-mode)
  :init
  (setq pixel-scroll-precision-use-momentum t
        pixel-scroll-precision-momentum-seconds 0.25
        pixel-scroll-precision-momentum-tick (/ 1.0 60)
        ;; Don't animate discrete mouse-wheel or keyboard/page steps.
        pixel-scroll-precision-interpolate-mice nil
        pixel-scroll-precision-interpolate-page nil))
(setq-default line-spacing 0.15)

;; Apply a visible pointer to both existing and daemon-created GUI frames.
(defconst my/emacs-mouse-color "#f8f8f2")

(add-to-list 'default-frame-alist
             `(mouse-color . ,my/emacs-mouse-color))

(defun my/set-emacs-mouse-color (&optional frame)
  "Use a light mouse pointer on graphical FRAME.

Also set the frame parameter explicitly because some X toolkits ignore the
value passed only through `set-mouse-color`."
  (let ((frame (or frame (selected-frame))))
    (when (display-graphic-p frame)
      (set-frame-parameter frame 'mouse-color my/emacs-mouse-color)
      (with-selected-frame frame
        (set-mouse-color my/emacs-mouse-color)))))

(add-hook 'after-make-frame-functions #'my/set-emacs-mouse-color)
(add-hook 'server-after-make-frame-hook
          (lambda () (my/set-emacs-mouse-color (selected-frame))))
(my/set-emacs-mouse-color (selected-frame))

;; Theme / fonts / global variables
(setq doom-theme 'ef-dream
      doom-font (font-spec :family "IBM Plex Mono" :size 14)
      doom-variable-pitch-font (font-spec :family "IBM Plex Sans" :size 14 :weight 'normal)
      display-line-numbers-type t
      browse-url-firefox-program "librewolf"
      user-full-name "tetraphz"
      user-mail-address "tetraphosphorus@gmail.com"
      confirm-kill-emacs nil
      search-default-mode #'char-fold-to-regexp)

;; Keep the dark theme visible through slight background transparency.
;; alpha-background is opacity (100 = opaque); alpha stays at 100 so text
;; and UI elements are not faded along with the background.
(defconst my/doom-background-opacity 90)
(defvar my/doom-transparent-background t)

(defun my/toggle-doom-transparent-background ()
  "Toggle transparency of the current and future graphical Emacs frames."
  (interactive)
  (setq my/doom-transparent-background
        (not my/doom-transparent-background))
  (let ((alpha-background (if my/doom-transparent-background
                              my/doom-background-opacity
                            100))
        (alpha 100))
    (dolist (frame (frame-list))
      (set-frame-parameter frame 'alpha-background alpha-background)
      (set-frame-parameter frame 'alpha alpha))
    (setq default-frame-alist
          (assq-delete-all 'alpha-background default-frame-alist))
    (setq default-frame-alist
          (assq-delete-all 'alpha default-frame-alist))
    (push `(alpha-background . ,alpha-background) default-frame-alist)
    (push `(alpha . ,alpha) default-frame-alist)
    (message "Emacs background transparency %s"
             (if my/doom-transparent-background "enabled" "disabled"))))

(setq default-frame-alist
      (assq-delete-all 'alpha-background default-frame-alist))
(setq default-frame-alist
      (assq-delete-all 'alpha default-frame-alist))
(push `(alpha-background . ,(if my/doom-transparent-background
                               my/doom-background-opacity
                             100))
      default-frame-alist)
(push '(alpha . 100) default-frame-alist)

(map! :leader "t o" #'my/toggle-doom-transparent-background)

;; Add local bin directory to Emacs's PATH
(setenv "PATH" (concat (getenv "PATH") ":/home/tetra/.local/bin"))
(add-to-list 'exec-path "/home/tetra/.local/bin")

(use-package! evil
  :defer t
  :config
  (setq +evil-want-o/O-to-continue-comments nil))

(use-package! evil-owl
  :hook (doom-first-input . evil-owl-mode)
  :config
  (setq evil-owl-display-method 'posframe
        evil-owl-extra-posframe-args '(:width 50 :height 30)
        evil-owl-max-string-length 50))

(use-package! doom-modeline
  :defer t
  :config
  (setq doom-modeline-height 15))

(use-package! dired-x
  :config
  (setq dired-omit-files
        (concat dired-omit-files "\\|^\\..*$")))


(use-package! treemacs
  :defer t
  :config
  (setq treemacs-text-scale -2))

(use-package! projectile
  :defer t
  :config
  (setq projectile-run-use-comint-mode t))

;; ---------------------------------------------------------------------------
;; Writing / spelling
;; ---------------------------------------------------------------------------
(use-package! jinx
  :after vertico
  :hook (emacs-startup . global-jinx-mode)
  :bind (("M-$" . jinx-correct)
         ("C-M-$" . jinx-languages))
  :init
  (setq jinx-languages "es_MX en_US"
        jinx-delay 1.0)
  :config
  (add-to-list 'vertico-multiform-categories
               '(jinx (vertico-grid-annotate . 25)))
  (vertico-multiform-mode 1))

(use-package! mixed-pitch
  :hook (text-mode . mixed-pitch-mode))

;; ---------------------------------------------------------------------------
;; Dashboard behavior
;; ---------------------------------------------------------------------------
;; Let new buffers replace the Doom dashboard in new frames.
(defun my/doom-dashboard-replaceable (&rest _)
  "Make the *doom* buffer's window not dedicated so other buffers can replace it."
  (when (string= (buffer-name) "*doom*")
    (set-window-dedicated-p (selected-window) nil)))

(add-hook 'window-configuration-change-hook #'my/doom-dashboard-replaceable)

;; ---------------------------------------------------------------------------
;; Org mode
;; ---------------------------------------------------------------------------
(defconst my/org-root-dir "/media/sync/gtd/")
(defconst my/org-system-dir (expand-file-name "sistema/" my/org-root-dir))
(defconst my/org-ideas-dir (expand-file-name "ideas/" my/org-root-dir))
(defconst my/org-inbox-file (expand-file-name "inbox.org" my/org-system-dir))
(defconst my/org-tasks-file (expand-file-name "tareas.org" my/org-system-dir))
(defconst my/org-projects-file (expand-file-name "proyectos.org" my/org-system-dir))
(defconst my/org-agenda-file (expand-file-name "agenda.org" my/org-system-dir))
(defconst my/org-routines-file (expand-file-name "rutinas.org" my/org-system-dir))
(defconst my/org-project-ideas-file (expand-file-name "proyectos.org" my/org-ideas-dir))
(defconst my/org-learning-file (expand-file-name "aprendizaje.org" my/org-ideas-dir))
(defconst my/org-reflections-file (expand-file-name "reflexiones.org" my/org-ideas-dir))
(defconst my/org-trash-file (expand-file-name "trash.org" my/org-root-dir))
(defconst my/org-bibliography-file (expand-file-name "biblio.bib" my/org-root-dir))
(defconst my/org-journal-dir (expand-file-name "journal/" my/org-root-dir))
(defconst my/org-autolith-file (expand-file-name "~/.local/share/autolith/tasks.org"))

(defun my/org-agenda-skip-if-in-section (section)
  "Skip the current subtree when it lives under SECTION."
  (let ((subtree-end (save-excursion (org-end-of-subtree t)))
        (path (org-get-outline-path t t)))
    (when (member section path)
      subtree-end)))

(defun my/org-agenda-skip-unless-in-section (section)
  "Skip the current subtree unless it lives under SECTION."
  (let ((subtree-end (save-excursion (org-end-of-subtree t)))
        (path (org-get-outline-path t t)))
    (unless (member section path)
      subtree-end)))

(defun my/org-agenda-skip-active-backlog ()
  "Skip paused tasks and anything already on the calendar."
  (or (my/org-agenda-skip-if-in-section "En pausa / revisar semanalmente")
      (org-agenda-skip-entry-if 'scheduled 'deadline)))

(use-package! org
  :defer t
  :config
  (setq org-directory my/org-root-dir
        org-use-fast-todo-selection 'expert
        org-todo-keywords '((sequence "TODO(t)" "NEXT(n)" "WAIT(w@/!)" "HOLD(h@/!)" "|" "DONE(d!)" "CANCELLED(c@)"))
        org-todo-keyword-faces '(("NEXT" . org-warning)
                                 ("WAIT" . shadow)
                                 ("HOLD" . shadow)
                                 ("CANCELLED" . shadow))
        org-log-done 'time
        org-log-redeadline 'time
        org-log-reschedule 'time
        org-default-notes-file my/org-inbox-file
        org-agenda-files (list my/org-inbox-file
                               my/org-tasks-file
                               my/org-projects-file
                               my/org-agenda-file
                               my/org-routines-file
                               my/org-project-ideas-file
                               my/org-learning-file
                               my/org-reflections-file)
        org-agenda-window-setup 'current-window
        org-agenda-start-with-log-mode t
        org-deadline-warning-days 7
        org-agenda-block-separator ?─
        org-refile-use-outline-path 'file
        org-outline-path-complete-in-steps nil
        org-refile-targets `((,my/org-tasks-file :maxlevel . 3)
                             (,my/org-projects-file :maxlevel . 2)
                             (,my/org-agenda-file :maxlevel . 1)
                             (,my/org-project-ideas-file :maxlevel . 2)
                             (,my/org-learning-file :maxlevel . 2)
                             (,my/org-reflections-file :maxlevel . 2))
        org-capture-templates
        `(("i" "Inbox / tarea" entry
           (file+headline ,my/org-inbox-file "Tareas")
           "* %?\n%U\n")
          ("I" "Inbox / idea" entry
           (file+headline ,my/org-inbox-file "Ideas")
           "* %?\n%U\n")
          ("A" "Inbox / aprendizaje" entry
           (file+headline ,my/org-inbox-file "Aprendizaje")
           "* %?\n%U\n")
          ("l" "Inbox / link" entry
           (file+headline ,my/org-inbox-file "Links")
           "* %?\n%U\n%a\n")
          ("u" "Autolith / tarea" entry
           (file ,my/org-autolith-file)
           "* TODO %?\n%U\n%i\n")
          ("d" "Diario de sueños" entry
           (file+datetree "/media/sync/roam/20250918133306-suenos.org")
           "* %U\n%?"))
        org-agenda-custom-commands
        `(("g" "GTD dashboard"
           ((agenda ""
                    ((org-agenda-span 1)
                     (org-agenda-overriding-header "Hoy")))
            (tags "LEVEL=2"
                  ((org-agenda-files (list ,my/org-inbox-file))
                   (org-agenda-overriding-header "Inbox por procesar")))
            (todo "NEXT"
                  ((org-agenda-files (list ,my/org-tasks-file))
                   (org-agenda-skip-function '(my/org-agenda-skip-if-in-section "En pausa / revisar semanalmente"))
                   (org-agenda-overriding-header "Siguientes acciones")))
            (todo "TODO"
                  ((org-agenda-files (list ,my/org-tasks-file))
                   (org-agenda-skip-function #'my/org-agenda-skip-active-backlog)
                   (org-agenda-overriding-header "Backlog activo")))
            (tags "STATUS=\"active\""
                  ((org-agenda-files (list ,my/org-projects-file))
                   (org-agenda-overriding-header "Proyectos activos")))))
          ("u" "Autolith" alltodo ""
           ((org-agenda-files (list ,my/org-autolith-file))
            (org-agenda-overriding-header "Autolith")))
          ("n" "Siguientes acciones"
           ((todo "NEXT"
                  ((org-agenda-files (list ,my/org-tasks-file))
                   (org-agenda-skip-function '(my/org-agenda-skip-if-in-section "En pausa / revisar semanalmente"))
                   (org-agenda-overriding-header "Todas las siguientes acciones")))))
          ("r" "Revisión semanal"
           ((agenda ""
                    ((org-agenda-span 7)
                     (org-agenda-start-on-weekday 1)
                     (org-agenda-overriding-header "Semana")))
            (tags "LEVEL=2"
                  ((org-agenda-files (list ,my/org-inbox-file))
                   (org-agenda-overriding-header "Inbox")))
            (tags "STATUS=\"active\""
                  ((org-agenda-files (list ,my/org-projects-file))
                   (org-agenda-overriding-header "Proyectos activos")))
            (todo "NEXT|TODO"
                  ((org-agenda-files (list ,my/org-tasks-file))
                   (org-agenda-skip-function '(my/org-agenda-skip-if-in-section "En pausa / revisar semanalmente"))
                   (org-agenda-overriding-header "Tareas activas")))
            (todo "NEXT|TODO"
                  ((org-agenda-files (list ,my/org-tasks-file))
                   (org-agenda-skip-function '(my/org-agenda-skip-unless-in-section "En pausa / revisar semanalmente"))
                   (org-agenda-overriding-header "En pausa / revisar semanalmente")))
            (tags "STATUS=\"paused\""
                  ((org-agenda-files (list ,my/org-projects-file))
                   (org-agenda-overriding-header "Proyectos en pausa")))))))


  (add-to-list 'org-modules 'org-habit)
  (add-to-list 'org-modules 'org-depend))

(use-package! org-roam
  :defer t
  :config
  (setq org-roam-directory "/media/sync/roam")
  (setq org-roam-completion-everywhere t)
  (setq org-roam-mode-sections
        (list #'org-roam-backlinks-section
              #'org-roam-reflinks-section
              #'org-roam-unlinked-references-section)))

(use-package! org-journal
  :defer t
  :config
  (setq org-journal-dir my/org-journal-dir
        org-journal-enable-agenda-integration t
        org-journal-file-type 'weekly
        org-journal-file-format "%Y%m%d.org"
        org-icalendar-store-UID t
        org-icalendar-include-todo "all"
        org-icalendar-combined-agenda-file "/media/sync/gtd/cal.ics")
  (add-to-list 'org-agenda-files org-journal-dir))

(use-package! org-node
  :defer t
  :init
  (keymap-set global-map "M-o" org-node-global-prefix-map)
  (with-eval-after-load 'org
    (keymap-set org-mode-map "M-o" org-node-org-prefix-map))
  :config
  (setq org-mem-do-sync-with-org-id t)
  (setq org-mem-watch-dirs
        (list "/media/sync/roam/" "/media/uni/" "/media/sync/gtd/"))
  (org-mem-updater-mode)
  (org-node-cache-mode)
  (org-node-roam-accelerator-mode)
  (setq org-node-creation-fn #'org-node-new-via-roam-capture)
  (setq org-node-file-slug-fn #'org-node-slugify-like-roam-default)
  (setq org-node-file-timestamp-format "%Y%m%d%H%M%S-"))

(use-package! org-transclusion
  :after org
  :init
  (map!
   :map global-map "<f12>" #'org-transclusion-add
   :leader
   :prefix "n"
   :desc "Org Transclusion Mode" "t" #'org-transclusion-mode))

(use-package! org-krita
  :config
  (add-hook 'org-mode-hook 'org-krita-mode))

(use-package! reftex
  :defer t
  :config
  (setq reftex-default-bibliography my/org-bibliography-file))

;; ---------------------------------------------------------------------------
;; AI / gptel / llm
;; ---------------------------------------------------------------------------
(after! gptel
  (setq gptel-default-mode 'org-mode)
  (gptel-make-openai "ChatGPT"
    :key (lambda () (my/auth-source-secret "api.openai.com"))
    :stream t))

(use-package! aidermacs
  :bind (("C-c a" . aidermacs-transient-menu))
  :config
  (setenv "OPENAI_API_KEY" (my/auth-source-secret "api.openai.com"))
  :custom
  (aidermacs-default-chat-mode 'architect)
  (aidermacs-default-model "openai/gpt-6.1-luna"))

;; Use agent-shell with Pi through the ACP adapter.  npx downloads the pinned
;; adapter on first use and then reuses npm's local cache.
(use-package! agent-shell
  :commands (agent-shell-pi-start-agent)
  :init
  (setq agent-shell-pi-acp-command
        '("npx" "--yes" "--package" "pi-acp@0.0.33" "pi-acp"))
  :bind (("C-c A" . agent-shell-pi-start-agent)))

;; The Nix launcher sources script/launcher-cli.sh from the matching Lisp package.
(let* ((bin (file-truename "~/.local/bin/autolith"))
       (library (when (file-executable-p bin)
                  (with-temp-buffer
                    (insert-file-contents-literally bin)
                    (when (re-search-forward "^source \"\\(/nix/store/[^/]+\\)/script/launcher-cli.sh\"" nil t)
                      (expand-file-name "emacs/autolith.el" (match-string 1)))))))
  (when (and library (file-readable-p library))
    (autoload 'autolith-agent-shell library "Chat with Autolith using Emacs tools." t)
    (autoload 'autolith-ide library "Start Autolith with a SLY REPL." t)
    (with-eval-after-load 'autolith
      (setq autolith-command (list bin "acp")))
    (keymap-global-set "C-c U" #'autolith-agent-shell)))

;; HQ's default labeller forwards session text to an external CLI, including
;; from the sidebar's bulk action.  Block the shared entry point.
(defun my/agent-shell-hq-label-disabled (&rest _)
  (user-error "External session labelling is disabled"))

(with-eval-after-load 'agent-shell-hq-label
  (advice-add 'agent-shell-hq-label :override #'my/agent-shell-hq-label-disabled))

(use-package! agent-shell-hq
  :bind (("C-c u h" . agent-shell-hq-toggle)
         ("C-c u p" . agent-shell-hq-peek)))

(defun my/autolith-capture ()
  "Draft a local Org task, including the selected region if any."
  (interactive)
  (make-directory (file-name-directory my/org-autolith-file) t)
  (org-capture nil "u"))

(defun my/autolith-agenda ()
  "List open Autolith tasks without mixing in the GTD files."
  (interactive)
  (unless (file-exists-p my/org-autolith-file)
    (user-error "Capture a first task with C-c u c"))
  (org-agenda nil "u"))

(defvar my/autolith-dictation nil "Current local dictation process.")

(defun my/autolith-insert-transcript (target tick text)
  "Insert TEXT at TARGET only if the original draft still matches TICK."
  (unless (and (marker-buffer target)
               (with-current-buffer (marker-buffer target)
                 (and (= tick (buffer-chars-modified-tick))
                      (not buffer-read-only)
                      (<= (point-min) target (point-max))
                      (ignore-errors
                        (atomic-change-group
                          (if (= (point) target)
                              (insert text)
                            (save-excursion (goto-char target) (insert text))))
                        t))))
    (let ((draft (generate-new-buffer "*Autolith dictation*")))
      (with-current-buffer draft (insert text))
      (display-buffer draft)
      (message "Original draft unavailable or changed; review %s" (buffer-name draft)))))

(defun my/autolith-dictate (language)
  "Toggle local dictation in LANGUAGE and insert the result for editing."
  (cond
   ((and my/autolith-dictation (process-live-p my/autolith-dictation))
    (unless (process-get my/autolith-dictation 'stopping)
      (interrupt-process my/autolith-dictation)
      (process-put my/autolith-dictation 'stopping t))
    (message "Transcribing…"))
   ((or (minibufferp) buffer-read-only)
    (user-error "Start dictation in an editable buffer"))
   (t
    (let* ((target (point-marker))
           (tick (buffer-chars-modified-tick))
           (default-directory (expand-file-name "~/"))
           (program (or (executable-find "autolith-dictate")
                        (user-error "autolith-dictate not found in PATH")))
           (errors (get-buffer-create "*Autolith dictation errors*"))
           (output ""))
      (with-current-buffer errors (erase-buffer))
      (setq my/autolith-dictation
            (make-process
             :name "autolith-dictate" :command (list program language)
             :connection-type 'pipe :coding 'utf-8-unix :stderr errors :noquery t
             :filter (lambda (_ chunk) (setq output (concat output chunk)))
             :sentinel
             (lambda (proc _event)
               (when (memq (process-status proc) '(exit signal))
                 (when (eq proc my/autolith-dictation)
                   (setq my/autolith-dictation nil))
                 (cond
                  ((not (and (eq (process-status proc) 'exit)
                             (zerop (process-exit-status proc))))
                   (message "Dictation failed; see *Autolith dictation errors*"))
                  ((string-blank-p output) (message "No speech detected"))
                  (t (my/autolith-insert-transcript target tick (string-trim output))))))))
      (message "Recording (%s); repeat the shortcut to stop" language)))))

(defun my/autolith-dictate-es () (interactive) (my/autolith-dictate "es"))
(defun my/autolith-dictate-en () (interactive) (my/autolith-dictate "en"))

(keymap-global-set "C-c u c" #'my/autolith-capture)
(keymap-global-set "C-c u a" #'my/autolith-agenda)
(keymap-global-set "C-c u y" #'my/autolith-dictate-es)
(keymap-global-set "C-c u t" #'my/autolith-dictate-en)

;; Show the existing Doom leader map immediately, without waiting for the
;; which-key idle timer. C-h still opens Emacs help.
(map! :leader
      (:prefix ("o u" . "Autolith")
       :desc "Chat"       "u" #'autolith-agent-shell
       :desc "IDE + SLY"  "i" #'autolith-ide
       :desc "Sesiones"   "h" #'agent-shell-hq-toggle
       :desc "Vista rápida" "p" #'agent-shell-hq-peek
       :desc "Capturar"   "c" #'my/autolith-capture
       :desc "Agenda"     "a" #'my/autolith-agenda
       :desc "Voz ES"     "y" #'my/autolith-dictate-es
       :desc "Voz EN"     "t" #'my/autolith-dictate-en))

(defun my/doom-which-key ()
  "Show the Doom leader and accept the next key as a leader binding."
  (interactive)
  (require 'which-key)
  (set-transient-map doom-leader-map)
  (which-key-show-keymap 'doom-leader-map t))

(keymap-global-set "<f1>" #'my/doom-which-key)

;; ---------------------------------------------------------------------------
;; Programming / LSP / DAP
;; ---------------------------------------------------------------------------
;; Eglot needs an explicit mapping for Nix's basedpyright executable.
(set-eglot-client! '(python-mode python-ts-mode)
                   '("basedpyright-langserver" "--stdio"))

(after! dap-mode
  (setq dap-python-debugger 'debugpy))

(use-package! pet
  :hook (python-base-mode . pet-mode))

(use-package! eglot-java
  :hook ((java-mode java-ts-mode) . eglot-java-mode))

(use-package! platformio-mode
  :defer t
  :config
  (add-hook 'c++-mode-hook (lambda ()
                             (eglot-ensure)
                             (platformio-conditionally-enable))))

(use-package! glsl-mode
  :defer t)

(use-package! pddl-mode
  :defer t)

(use-package! gams-mode
  :defer t
  :config
  (setq gams-process-command-name "/home/tetra/prog/gams/gams47.6_linux_x64_64_sfx/gams"))

(use-package! leetcode
  :defer t
  :config
  (setq leetcode-language "cpp"))

;; ---------------------------------------------------------------------------
;; Misc utilities
;; ---------------------------------------------------------------------------
(use-package! elfeed
  :defer t
  :config
  (add-hook 'elfeed-search-mode-hook #'elfeed-update))

(use-package! calibredb
  :defer t
  :config
  (setq calibredb-root-dir "/media/books")
  (setq calibredb-db-dir (expand-file-name "metadata.db" calibredb-root-dir)))

(use-package! pomm
  :defer t
  :config
  (setq pomm-mode-line-mode t)
  (setq alert-default-style 'libnotify)
  (pomm-mode-line-mode))

(use-package! anki-editor
  :defer t)
