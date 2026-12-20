;;; -*- lexical-binding: t -*-

(require 'org)
(require 'org-clock)

;; timebuckets: headings tagged :@bucket: are things to clock time into.
;; nested buckets render as Parent::Child.
(defun u:org-get-bucket-name ()
  "Build a 'Parent::Child' string using only ancestors tagged with :@bucket:."
  (let (buckets)
    (save-excursion
      (while (org-up-heading-safe)
        (when (member "@bucket" (org-get-tags nil t))
          (push (org-get-heading t t t t) buckets))))
    (setq buckets (append buckets (list (org-get-heading t t t t))))
    (string-join buckets "::")))

(defun u:org-apply-bucket-heading ()
  "If clocking into a :@bucket: heading, format the task name as Parent::Child."
  (when (and (org-clocking-p)
             (member "@bucket" (org-get-tags org-clock-hd-marker t)))
    (let ((bucket-name (with-current-buffer (marker-buffer org-clock-hd-marker)
                         (org-with-wide-buffer
                          (goto-char org-clock-hd-marker)
                          (u:org-get-bucket-name)))))
      (setq org-clock-heading bucket-name)
      (setq org-clock-current-task bucket-name)
      (org-clock-update-mode-line))))

(add-hook 'org-clock-in-hook #'u:org-apply-bucket-heading -10)

(defun u:org-clock-in-timebucket ()
  "Select a :@bucket: heading (formatted as Parent::Child) and clock in."
  (interactive)
  (let* ((entries (org-map-entries
                   (lambda ()
                     (cons (u:org-get-bucket-name)
                           (point-marker)))
                   "+@bucket"
                   'agenda))
         (choice (completing-read "Clock into timebucket: " entries nil t))
         (marker (cdr (assoc choice entries))))
    (when marker
      (with-current-buffer (marker-buffer marker)
        (save-excursion
          (goto-char marker)
          (org-clock-in))))))

(global-set-key (kbd "C-c b") #'u:org-clock-in-timebucket)

;; org-clock status -> i3 statusbar
(defvar u:clock-status-file "~/.cache/emacs-clock-status"
  "file i3pystatus reads to display the current org-clock task")

(defvar u:clock-status-timer nil
  "timer that periodically refreshes u:clock-status-file when clocked in")

(defun u:clock-status-string ()
  "session/today/total minutes on the clocked-in task, plus its heading.
org-clock-sum skips the running CLOCK line, so the current session is
added to today and total by hand."
  (let* ((midnight (float-time (apply #'encode-time
				      (append '(0 0 0) (nthcdr 3 (decode-time))))))
	 (session (floor (float-time (time-since org-clock-start-time)) 60))
	 (since-midnight (floor (- (float-time) midnight) 60))
	 (sums (with-current-buffer (marker-buffer org-clock-hd-marker)
		 (org-with-wide-buffer
		  (goto-char org-clock-hd-marker)
		  (cons (org-clock-sum-current-item midnight)
			(org-clock-sum-current-item)))))
	 (today (+ (car sums) (min session since-midnight)))
	 (total (+ (cdr sums) session)))
    (format "%s/%s/%s (%s)"
	    (org-duration-from-minutes session)
	    (org-duration-from-minutes today)
	    (org-duration-from-minutes total)
	    org-clock-current-task)))

(defun u:write-clock-status ()
  "write the current clock status to u:clock-status-file"
  (with-temp-file u:clock-status-file
    (insert (if (org-clocking-p)
		(u:clock-status-string)
	      ""))))

(defun u:start-clock-status-timer ()
  "start refreshing the clock status file every 30 seconds"
  (u:write-clock-status)
  (unless u:clock-status-timer
    (setq u:clock-status-timer
	  (run-with-timer 30 30 #'u:write-clock-status))))

(defun u:stop-clock-status-timer ()
  "stop refreshing the timer; clear clock status file"
  (when u:clock-status-timer
    (cancel-timer u:clock-status-timer)
    (setq u:clock-status-timer nil))
  (u:write-clock-status))

(add-hook 'org-clock-in-hook #'u:start-clock-status-timer)
(add-hook 'org-clock-out-hook #'u:stop-clock-status-timer)
(add-hook 'org-clock-cancel-hook #'u:stop-clock-status-timer)
(add-hook 'org-clock-after-resume-hook #'u:start-clock-status-timer)

(provide 'u-org-clock)
