;;; init.el -*- lexical-binding: t -*-
;; entry point.  the actual configuration is split by topic into
;; lisp/u-*.el; see README.org for what lives where.

(require 'use-package)
(setq use-package-verbose t
      gc-cons-threshold (* 50 1024 1024))

(defvar on-phone-p
  (or (getenv "TERMUX_VERSION")
      (getenv "ANDROID_ROOT"))
  "non-nil in termux/android")

;; home-manager links lisp/ into ~/.emacs.d; on the phone init.el is a
;; symlink into the repo, so look next to the real init.el too
(dolist (dir (list (expand-file-name "lisp" user-emacs-directory)
		   (expand-file-name "lisp" (file-name-directory
					     (file-truename load-file-name)))))
  (when (file-directory-p dir)
    (add-to-list 'load-path dir)))

(require 'u-core)       ; evil, helm, completion, looks
(require 'u-dev)        ; lsp, languages, vterm, magit, latex, pdfs
(require 'u-org)        ; org-mode, agenda keys, refile, org packages
(require 'u-org-clock)  ; timebuckets, clock status -> i3 statusbar
(require 'u-school)     ; bell schedules built from main.org
(require 'u-gradebook)  ; grades from :@assignment: headings

;; personal settings (agenda files, views, capture templates) live
;; next to the org files themselves
(let ((private-config "~/org/private.org"))
  (when (file-exists-p private-config)
    (org-babel-load-file private-config)))
