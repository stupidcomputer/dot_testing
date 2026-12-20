;;; -*- lexical-binding: t -*-

;; lsps and friends
(use-package lsp-mode
  :ensure t
  :hook ((python-mode . lsp)
	 (nix-mode . lsp)
	 (tex-mode . lsp)
	 ;; auctex's LaTeX-mode doesn't run tex-mode-hook
	 (LaTeX-mode . lsp))
  :commands (lsp lsp-deferred))

;; lang-specific modes
(use-package nix-mode
  :ensure t
  :mode "\\.nix\\'")

(use-package python-mode
  :ensure t
  :mode ("\\.py\\'" . python-mode))

(use-package ledger-mode
  :ensure t
  :mode "\\.ledger\\'"
  :init
  (setq ledger-binary-path "hledger"
	ledger-mode-should-check-version nil
	ledger-report-links-in-register nil
	ledger-report-auto-width nil
	ledger-default-date-format "%Y-%m-%d"))

(use-package gnuplot :ensure t)
(use-package htmlize :ensure t)
(use-package magit :ensure t)

;; latex
(use-package auctex
  :defer t
  :ensure t)

(use-package latex-preview-pane
  :defer t
  :ensure t
  :config
  (latex-preview-pane-enable))

;; pdf-tools
(use-package pdf-tools
  :ensure t
  :if (not on-phone-p)
  :config
  (pdf-tools-install)
  (add-hook 'pdf-view-mode-hook (lambda () (display-line-numbers-mode -1))))

;; vterm
(use-package vterm :ensure t)

(defun u:new-frame-with-vterm ()
  "Create a new frame and immediately open vterm in it."
  (interactive)
  (require 'vterm)
  (let ((new-frame (make-frame '((explicit-vterm . t)))))
    (select-frame new-frame)
    (delete-other-windows)
    ;; Force vterm to take full window
    (let ((default-directory "~"))
      (let ((vterm-buffer (vterm "vterm (emacs)")))
	(switch-to-buffer vterm-buffer)
	(delete-other-windows)))))

(defun u:vterm-run-command (command)
  "Execute string COMMAND in a new vterm buffer."
  (interactive "sCommand: ")
  (let ((buffer (vterm (concat "*" command "*"))))
    (with-current-buffer buffer
      (vterm-send-string command)
      (vterm-send-return))))

(provide 'u-dev)
