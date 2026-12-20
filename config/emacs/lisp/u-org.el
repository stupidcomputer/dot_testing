;;; u-org.el --- org-mode and its packages -*- lexical-binding: t -*-

(defvar u:org-structural-tags
  '("@assignment"
    "@bucket"
    "@class"
    "@club"
    "@monolith"
    "@organization"
    "@period"
    "@project"
    "@schoolday"
    "@target")
  "non-inheritable tags marking what kind of thing a heading is")

(use-package org
  :ensure t
  :init
  (setq org-directory "~/org"
	org-default-notes-file (concat org-directory "/inbox.org")
	org-journal-dir "~/org/journal"
	org-treat-insert-todo-heading-as-state-change t
	org-log-into-drawer t
	org-log-redeadline 'time
	org-log-reschedule 'time
	org-agenda-span 14
	org-agenda-sticky t
	org-agenda-show-future-repeats 'next
	org-agenda-dim-blocked-tasks nil
	org-agenda-inhibit-startup t
	org-agenda-ignore-properties '(stats)
	org-todo-keywords '((sequence "TODO(t!)" "PLANNING(p!)" "IN-PROGRESS(i@/!)"
				      "VERIFYING(v!)" "BLOCKED(b@)"  "|" "DONE(d!)"
				      "OBE(o@!)" "WONT-DO(w@/!)" "DUE-PASSED(a@!)" ))
	org-tags-exclude-from-inheritance u:org-structural-tags
	;; refile into headings tagged :@target:, picked by outline path
	org-refile-targets '((org-agenda-files :tag . "@target"))
	org-refile-use-outline-path 'file
	org-outline-path-complete-in-steps nil
	org-confirm-babel-evaluate nil
	org-read-date-force-compatible-dates nil)
  :config
  (require 'org-habit)
  (org-babel-do-load-languages
   'org-babel-load-languages
   '((shell . t)
     (gnuplot . t)
     (python . t)))
  ;; org-agenda doesn't show that annoying dialog
  (add-to-list 'safe-local-variable-values '(type . org))
  ;; no line numbers, no completion popups, long lines truncated
  (add-hook 'org-mode-hook (lambda ()
			     (display-line-numbers-mode -1)
			     (company-mode -1)
			     (setq truncate-lines t)))
  (advice-add #'org-agenda-finalize :before #'u:org-agenda-mark-habits)
  :bind
  (("C-c l" . org-store-link)
   ("C-c c" . org-capture)
   ("C-c L" . org-capture)
   ("C-c a" . (lambda () (interactive) (org-agenda nil "a")))
   ("C-c A" . (lambda () (interactive) (org-agenda nil "w")))
   ("C-c C-a" . (lambda () (interactive) (org-ql-view "Daily agenda")))
   ("C-c C-S-a" . (lambda () (interactive) (org-ql-view "Weekly agenda")))
   ("C-c h" . (lambda () (interactive) (org-ql-view "Habits")))
   ("C-c s" . (lambda () (interactive) (org-agenda-schedule nil "+1d")))
   ("C-c y" . org-todo-yesterday)
   ("C-c O" . org-journal-open-current-journal-file)
   ("C-c o" . (lambda () (interactive) (find-file "~/org/main.org")))
   :map org-mode-map
   ("<C-tab>" . u:helm-org-jump)
   ("C-c d" . u:org-open-external-directory)))

(defun u:helm-org-jump ()
  "jump to any heading in the current buffer, picked by outline path"
  (interactive)
  ;; org-refile has to be loaded before the let, or the let binds these
  ;; lexically and org-refile never sees them
  (require 'org-refile)
  (let ((org-refile-targets '((nil :maxlevel . 9)))
	(org-refile-use-outline-path t))
    (org-refile '(4))))

;; see https://emacs.stackexchange.com/questions/13360/org-habit-graph-on-todo-list-agenda-view
;; show consistency graphs for org-habits
(defun u:org-agenda-mark-habits ()
  "Mark all habits in current agenda for graph display."
  (let ((cursor (point))
	item data)
    (while (setq cursor (next-single-property-change cursor 'org-marker))
      (setq item (get-text-property cursor 'org-marker))
      (when (and item (org-is-habit-p item))
	(with-current-buffer (marker-buffer item)
	  (setq data (org-habit-parse-todo item)))
	(put-text-property cursor
			   (next-single-property-change cursor 'org-marker)
			   'org-habit-p data)))))

;; headings about something with its own directory (a class, a club,
;; ...) point at it with this property; it's inherited, so C-c d works
;; anywhere inside the subtree
(defvar u:org-external-directory-property "external_directory_reference"
  "property naming the directory that belongs to a heading")

(defun u:org-open-external-directory ()
  "open the directory referenced by the current subtree in dired"
  (interactive)
  (let ((dir (org-entry-get nil u:org-external-directory-property t)))
    (unless dir
      (user-error "no %s here; set one with M-x u:org-set-external-directory"
		  u:org-external-directory-property))
    (dired dir)))

(defun u:org-set-external-directory (dir)
  "point the heading at point to DIR"
  (interactive (list (read-directory-name "Directory: " org-directory nil t)))
  (org-entry-put nil u:org-external-directory-property
		 (abbreviate-file-name (directory-file-name dir))))

;; org packages
(use-package org-ql :ensure t)
(use-package org-journal :ensure t)
(use-package org-drill :ensure t)
(use-package org-contacts
  :ensure t
  :after org
  :custom (org-contacts-files '("~/org/contacts.org")))

(use-package anki-editor
  :ensure t
  :config
  (setq anki-editor-create-decks t))

(use-package evil-org
  :ensure t
  :after org
  :hook (org-mode . (lambda ()
		      (unless noninteractive
			(evil-org-mode))))
  :config
  ;; this seems hacky but there doesn't seem to be a better solution
  (require 'evil-org-agenda)
  (evil-org-agenda-set-keys)
  (evil-org-set-key-theme '(navigation insert textobjects additional calendar)))

(provide 'u-org)
