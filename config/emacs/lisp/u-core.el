;;; -*- lexical-binding: t -*-

;; evil
(use-package evil
  :ensure t
  :init
  (setq evil-want-keybinding nil
	evil-undo-system 'undo-redo
	evil-want-C-w-delete nil
	evil-want-C-w-in-emacs-state t)
  :config
  (evil-mode 1)
  (define-key evil-motion-state-map (kbd ":") 'evil-ex)
  (define-key evil-motion-state-map (kbd ";") 'evil-ex))

(use-package evil-collection
  :ensure t
  :config
  (evil-collection-init))

;; helm
(use-package helm
  :ensure t
  :config
  (helm-mode 1)
  (setq helm-M-x-fuzzy-match 1
	helm-input-idle-delay 0.01
	helm-buffers-fuzzy-matching 1)
  (defun u:helm-multi-configs ()
    "Bring up a Helm menu for important files"
    (interactive)
    (let ((config-dirs '("~/org/"
			 "~/dots/")))
      (helm :sources (helm-build-sync-source "Multi-Repo Configs"
                       :candidates (lambda ()
                                     (mapcan (lambda (dir)
                                               (directory-files-recursively dir ""))
                                             config-dirs))
                       :fuzzy-match t
                       :action (helm-make-actions
				"Open file" #'find-file
				"Open in other window" #'find-file-other-window))
            :buffer "*helm-multi-configs*")))
  :bind
  (("M-x" . helm-M-x)
   ("C-<SPC>" . helm-buffers-list)
   ("M-<SPC>" . u:helm-multi-configs)
   ("C-x C-f" . helm-find-files)))

;; completion
(use-package company
  :ensure t
  :config
  (setq company-idle-delay 0.1
	company-minimum-prefix-length 1)
  (global-company-mode t))

;; yasnippet: snippets live in ~/org/snippets/<mode>/ (e.g. org-mode/anki-basic)
(defvar u:snippets-dir (expand-file-name "snippets" "~/org")
  "directory holding yasnippet snippets, one subdirectory per major mode")

(defun u:yas-reload-if-dir-exists (orig &rest args)
  "only load snippets when u:snippets-dir exists.
yasnippet warns about a missing dir, and prompts for one if
yas-snippet-dirs is empty, so skip loading entirely instead."
  (if (file-directory-p u:snippets-dir)
      (apply orig args)
    (message "yasnippet: %s not found, no snippets loaded" u:snippets-dir)))

(use-package yasnippet
  :ensure t
  :init
  (setq yas-snippet-dirs (list u:snippets-dir))
  :config
  ;; checked on every reload, so creating the dir later and running
  ;; M-x yas-reload-all picks it up without restarting emacs
  (advice-add 'yas-reload-all :around #'u:yas-reload-if-dir-exists)
  (condition-case err
      (yas-global-mode 1)
    (error (message "yasnippet: failed to load snippets: %s"
                    (error-message-string err)))))

(which-key-mode)

;; general behaviour
(setq custom-file "~/.emacs.d/custom.el"
      make-backup-files nil
      inhibit-splash-screen t
      custom-safe-themes t
      warning-minimum-level :error
      visible-bell t
      ;; prevent the simulated terminal bell from ringing
      ring-bell-function 'ignore
      calendar-week-start-day 1
      frame-title-format '("emacs(" mode-name ") - %b - %f"))
(setq-default indent-tabs-mode nil)
(add-to-list 'warning-suppress-types '(t))
(global-auto-revert-mode)

;; eye-candy and aesthetics
(use-package gruvbox-theme :ensure t)
(menu-bar-mode -1)
(tool-bar-mode -1)
(add-to-list 'default-frame-alist '(font . "Fantasque Sans Mono-13"))

(add-hook 'prog-mode-hook 'display-line-numbers-mode)
(add-hook 'text-mode-hook 'display-line-numbers-mode)

(provide 'u-core)
