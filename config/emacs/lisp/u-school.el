;;; u-school.el --- bell schedules built from main.org -*- lexical-binding: t -*-

(require 'org)
(require 'cl-lib)
(require 'seq)

(defvar u:school-file "~/org/main.org"
  "org file holding the :@class:, :@period: and :@schoolday: headings")

(defvar u:school-agenda-file "~/org/agenda.org"
  "file the school-day capture templates file events into")

(defvar u:school-schedules
  '((normal   "regular"    ?r)
    (late     "late start" ?l)
    (activity "activity"   ?a)
    (half     "half day"   ?h))
  "(ID NAME KEY) for every bell schedule.
ID names the classdata_<ID>schedule_* properties, NAME is shown in the
capture menu and in the \"School day\" event, and KEY is the capture
key: lowercase for the A variant, uppercase for B.")

(defvar u:school-variants '("A" "B")
  "the kinds of day that alternate; the first gets the lowercase key")

(defvar u:school--cache nil
  "(TICK . ENTRIES) for u:school-file, so it's only scanned on change")

(defun u:school--property (entry name)
  "the value of property NAME on ENTRY, compared case-insensitively"
  (cdr (assoc-string name (plist-get entry :properties) t)))

(defun u:school--entry-at-point ()
  "describe the :@class:/:@period:/:@schoolday: heading at point as a plist"
  (let ((tags (org-get-tags nil t)))
    (list :name (org-link-display-format (org-get-heading t t t t))
	  :tag (seq-find (lambda (tag) (not (string-prefix-p "@" tag))) tags)
	  :kind (cond ((member "@schoolday" tags) 'day)
		      ((member "@class" tags) 'class)
		      (t 'period))
	  :properties (org-entry-properties nil 'standard))))

(defun u:school-entries ()
  "every :@class:, :@period: and :@schoolday: heading in u:school-file"
  (with-current-buffer (find-file-noselect u:school-file)
    (let ((tick (buffer-chars-modified-tick)))
      (unless (eql (car u:school--cache) tick)
	(setq u:school--cache
	      (cons tick
		    (org-with-wide-buffer
		     (org-map-entries #'u:school--entry-at-point
				      "@class|@period|@schoolday" 'file)))))
      (cdr u:school--cache))))

(defun u:school--minutes (hhmm)
  "HH:MM as minutes since midnight"
  (pcase-let ((`(,h ,m) (mapcar #'string-to-number (split-string hhmm ":"))))
    (+ (* 60 h) m)))

(defun u:school-entry-times (entry schedule &optional variant)
  "(BEGIN . END), as HH:MM strings, when ENTRY meets during SCHEDULE.
with VARIANT, only when it also meets on VARIANT days."
  (let* ((prop (lambda (field)
		 (u:school--property
		  entry (format "classdata_%sschedule_%s" schedule field))))
	 (present (funcall prop "present"))
	 (begin (funcall prop "begin"))
	 (end (funcall prop "end"))
	 (occurrence (or (u:school--property entry "classdata_schedule_variation_occurrence")
			 ;; spelling from the original design notes
			 (u:school--property entry "classdata_schedule_variation_occurrance")
			 "AandB")))
    (when (and begin end
	       (not (member (downcase (or present "t")) '("nil" "no" "false")))
	       (or (null variant)
		   (let ((case-fold-search nil))
		     (string-match-p (regexp-quote variant) occurrence))))
      (cons begin end))))

(defun u:school-periods (schedule variant)
  "the classes and periods of a SCHEDULE day of kind VARIANT, in order.
each is (ENTRY BEGIN . END)."
  (sort (cl-loop for entry in (u:school-entries)
		 for times = (and (not (eq (plist-get entry :kind) 'day))
				  (u:school-entry-times entry schedule variant))
		 when times collect (cons entry times))
	(lambda (a b) (< (u:school--minutes (cadr a))
			 (u:school--minutes (cadr b))))))

(defun u:school-day-bounds (schedule periods)
  "(BEGIN . END) of a SCHEDULE day: the :@schoolday: heading's times,
or else the first and last of PERIODS"
  (or (seq-some (lambda (entry)
		  (and (eq (plist-get entry :kind) 'day)
		       (u:school-entry-times entry schedule)))
		(u:school-entries))
      (cons (cadr (car periods)) (cddr (car (last periods))))))

(defun u:school-schedule-name (schedule)
  (nth 1 (assq schedule u:school-schedules)))

(defun u:school-day-lines (schedule variant date)
  "the agenda.org headings for a SCHEDULE day of kind VARIANT on DATE.
DATE is a \"YYYY-MM-DD Day\" string."
  (let* ((periods (u:school-periods schedule variant))
	 (bounds (and periods (u:school-day-bounds schedule periods))))
    (unless periods
      (user-error "nothing in %s has classdata_%sschedule_begin/end times"
		  u:school-file schedule))
    (cons (format "**** School day (%s %s) <%s %s-%s> :momcalendar:"
		  (u:school-schedule-name schedule) variant
		  date (car bounds) (cdr bounds))
	  (cl-loop for (entry begin . end) in periods
		   for tag = (plist-get entry :tag)
		   collect (format "**** %s <%s %s-%s> :%sschoolschedule:"
				   (plist-get entry :name) date begin end
				   (if tag (concat tag ":") ""))))))

(defun u:school-day-template (schedule variant)
  "capture template text: prompt for a date, then lay out that day"
  (let ((date (format-time-string "%Y-%m-%d %a"
				  (org-read-date nil t nil "Date: "))))
    (string-join (u:school-day-lines schedule variant date) "\n")))

(defun u:school-capture-templates ()
  "capture templates (under the e prefix) for every schedule and variant"
  (cl-loop for (id name key) in u:school-schedules
	   append (cl-loop for variant in u:school-variants
			   for k = (if (equal variant (car u:school-variants))
				       key
				     (upcase key))
			   collect `(,(format "e%c" k)
				     ,(format "Insert %s school schedule (%s variant)"
					      name variant)
				     entry (file+datetree ,u:school-agenda-file)
				     (function ,(apply-partially #'u:school-day-template
								  id variant))))))

(defun u:school-show-schedule (schedule variant)
  "show what a SCHEDULE day of kind VARIANT looks like, to check main.org"
  (interactive
   (list (intern (completing-read "Schedule: "
				  (mapcar (lambda (s) (symbol-name (car s)))
					  u:school-schedules)
				  nil t))
	 (completing-read "Variant: " u:school-variants nil t)))
  (with-current-buffer (get-buffer-create "*school schedule*")
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert (string-join (u:school-day-lines schedule variant
					       (format-time-string "%Y-%m-%d %a"))
			   "\n")
	      "\n")
      (org-mode)
      (read-only-mode 1))
    (display-buffer (current-buffer))))

(defvar u:school--classes-cache nil
  "(ENTRIES . CLASSES), so the agenda can call u:school-classes per item")

(defun u:school-classes ()
  "(TAG . NAME) for every :@class: heading, in the order they meet"
  (let ((entries (u:school-entries)))
    (unless (eq (car u:school--classes-cache) entries)
      (setq u:school--classes-cache
	    (cons entries (u:school--compute-classes entries))))
    (cdr u:school--classes-cache)))

(defun u:school--compute-classes (entries)
  (let ((first-begin
	 (lambda (entry)
	   (or (cl-loop for (id) in u:school-schedules
			for times = (u:school-entry-times entry id)
			when times minimize (u:school--minutes (car times)))
	       most-positive-fixnum))))
    (mapcar (lambda (entry) (cons (plist-get entry :tag) (plist-get entry :name)))
	    (sort (seq-filter (lambda (entry)
				(and (eq (plist-get entry :kind) 'class)
				     (plist-get entry :tag)))
			      entries)
		  (lambda (a b) (< (funcall first-begin a)
				   (funcall first-begin b)))))))

(provide 'u-school)
