;;; -*- lexical-binding: t -*-

;;   for headlines tagged @class
;;   gradebook_components               formative tests
;;   gradebook_comp_formative_weight    0.20
;;   gradebook_comp_tests_weight        0.80
;;   gradebook_primary_subdivisions     sem1 sem2
;;   gradebook_prim_sem1_subdivisions   q1:0.425 q2:0.425 exam1:0.15
;;   gradebook_prim_sem2_subdivisions   q3:0.425 q4:0.425 exam2:0.15
;;   gradebook_bonus_sem1               5        (points added to sem1)
;;   gradebook_exempt                   exam2    (dropped, weights rescaled)
;;
;;   for headlines tagged @assignment
;;   gradebook_assignment_subdivision   q1
;;   gradebook_assignment_component     tests
;;   gradebook_max_points               20
;;   gradebook_points_awarded           18       (leave out until graded)
;;   gradebook_exempt                   t        (optional)
;;
;;   M-x u:gradebook-overview (C-c g) for all classes
;;   M-x u:gradebook-class (C-c G) shows one class

(require 'org)
(require 'cl-lib)
(require 'seq)
(require 'subr-x)

(defvar u:gradebook-letter-scale
  '((90 . "A") (80 . "B") (70 . "C") (60 . "D") (0 . "F"))
  "(MINIMUM . LETTER), highest first")

(defvar u:gradebook-buffer "*gradebook*")

(defvar u:gradebook-round-before-combining t
  "round subdivision grades to whole numbers before combining them.
skyward averages the rounded quarter marks (100 and 92 make a 96 semester),
not the exact percentages, so this keeps the gradebook in step with it.")

(defun u:gradebook--combinable (grade)
  "GRADE as it counts toward its parent subdivision"
  (if u:gradebook-round-before-combining
      (float (floor (+ grade 0.5)))
    grade))

;;;; reading the org files

(defun u:gradebook--property (properties name)
  (let ((value (cdr (assoc-string name properties t))))
    (and value (not (string-blank-p value)) (string-trim value))))

(defun u:gradebook--number (properties name)
  (let ((value (u:gradebook--property properties name)))
    (and value (string-to-number value))))

(defun u:gradebook--weighted-list (string)
  "parse \"q1:0.425 q2 exam1:0.15\" into ((NAME . WEIGHT) ...).
names without a weight split whatever is left of 1 between them."
  (let* ((items (mapcar (lambda (word)
			  (pcase (split-string word ":")
			    (`(,name ,weight) (cons name (string-to-number weight)))
			    (`(,name . ,_) (cons name nil))))
			(split-string (or string ""))))
	 (given (apply #'+ (delq nil (mapcar #'cdr items))))
	 (unweighted (seq-count (lambda (item) (null (cdr item))) items))
	 (share (if (> unweighted 0) (/ (max 0.0 (- 1.0 given)) unweighted) 0)))
    (mapcar (lambda (item) (cons (car item) (or (cdr item) share))) items)))

(defun u:gradebook--heading ()
  (org-link-display-format (org-get-heading t t t t)))

(defun u:gradebook--class-at-point ()
  "plist describing the :@class: heading at point"
  (let ((tags (org-get-tags nil t)))
    (list :name (u:gradebook--heading)
	  :tag (seq-find (lambda (tag) (not (string-prefix-p "@" tag))) tags)
	  :marker (point-marker)
	  :properties (org-entry-properties nil 'standard))))

(defun u:gradebook--owning-class-marker ()
  "marker of the closest :@class: ancestor of point, or nil"
  (save-excursion
    (catch 'found
      (while (org-up-heading-safe)
	(when (member "@class" (org-get-tags nil t))
	  (throw 'found (point-marker)))))))

(defun u:gradebook--assignment-at-point ()
  (let ((properties (org-entry-properties nil 'standard)))
    (list :name (u:gradebook--heading)
	  :marker (point-marker)
	  :class-marker (u:gradebook--owning-class-marker)
	  :tags (org-get-tags)
	  :subdivision (u:gradebook--property properties "gradebook_assignment_subdivision")
	  :component (u:gradebook--property properties "gradebook_assignment_component")
	  :max (u:gradebook--number properties "gradebook_max_points")
	  :awarded (u:gradebook--number properties "gradebook_points_awarded")
	  :exempt (member (u:gradebook--property properties "gradebook_exempt")
			  '("t" "yes" "true")))))

(defun u:gradebook-classes ()
  "every :@class: heading in the agenda files, with its assignments"
  (let ((classes (org-map-entries #'u:gradebook--class-at-point "@class" 'agenda))
	(assignments (org-map-entries #'u:gradebook--assignment-at-point
				      "@assignment" 'agenda)))
    (mapcar
     (lambda (class)
       (append class
	       (list :assignments
		     (seq-filter
		      (lambda (assignment)
			(let ((owner (plist-get assignment :class-marker)))
			  (if owner
			      (equal owner (plist-get class :marker))
			    (member (plist-get class :tag)
				    (plist-get assignment :tags)))))
		      assignments))))
     classes)))

(defun u:gradebook-class-has-data-p (class)
  (or (plist-get class :assignments)
      (seq-some (lambda (property) (string-prefix-p "gradebook_" (car property) t))
		(plist-get class :properties))))

;;;; computing grades

(defun u:gradebook--tree (class)
  "the subdivision tree of CLASS: (NAME WEIGHT CHILDREN), rooted at \"final\""
  (let ((properties (plist-get class :properties)))
    (list "final" 1.0
	  (mapcar (lambda (primary)
		    (list (car primary) (cdr primary)
			  (mapcar (lambda (sub) (list (car sub) (cdr sub) nil))
				  (u:gradebook--weighted-list
				   (u:gradebook--property
				    properties
				    (format "gradebook_prim_%s_subdivisions" (car primary)))))))
		  (u:gradebook--weighted-list
		   (u:gradebook--property properties "gradebook_primary_subdivisions"))))))

(defun u:gradebook--leaves (tree)
  (if (nth 2 tree)
      (mapcan #'u:gradebook--leaves (nth 2 tree))
    (list (car tree))))

(defun u:gradebook--components (class)
  "(NAME . WEIGHT) for every component of CLASS"
  (let ((properties (plist-get class :properties)))
    (mapcar (lambda (component)
	      (cons (car component)
		    (or (u:gradebook--number
			 properties (format "gradebook_comp_%s_weight" (car component)))
			(cdr component))))
	    (u:gradebook--weighted-list
	     (u:gradebook--property properties "gradebook_components")))))

(defun u:gradebook--graded-p (assignment)
  (and (plist-get assignment :awarded)
       (plist-get assignment :max)
       (> (plist-get assignment :max) 0)
       (not (plist-get assignment :exempt))))

(defun u:gradebook--leaf (class name assignments)
  "grade the leaf subdivision NAME from ASSIGNMENTS (already filtered to it).
returns (GRADE . COMPONENT-ROWS), each row (COMPONENT WEIGHT PERCENT
EARNED MAX); GRADE is nil when nothing is graded yet."
  (let* ((components (or (u:gradebook--components class) '((nil . 1.0))))
	 (rows (cl-loop
		for (component . weight) in components
		for graded = (seq-filter
			      (lambda (assignment)
				(and (u:gradebook--graded-p assignment)
				     (or (null component)
					 (equal component (plist-get assignment :component)))))
			      assignments)
		for earned = (apply #'+ (mapcar (lambda (a) (plist-get a :awarded)) graded))
		for max = (apply #'+ (mapcar (lambda (a) (plist-get a :max)) graded))
		when graded
		collect (list component weight (* 100.0 (/ earned (float max))) earned max)))
	 (total-weight (apply #'+ (mapcar #'cadr rows))))
    (ignore name)
    (cons (and rows (> total-weight 0)
	       (/ (apply #'+ (mapcar (lambda (row) (* (nth 1 row) (nth 2 row))) rows))
		  total-weight))
	  rows)))

(defun u:gradebook--evaluate (class tree assignments)
  "grade TREE for CLASS.  returns a plist with :name :weight :grade
:exempt :bonus :components and :children, mirroring TREE"
  (pcase-let* ((`(,name ,weight ,children) tree)
	       (properties (plist-get class :properties))
	       (exempt (member name (split-string
				     (or (u:gradebook--property properties "gradebook_exempt") ""))))
	       (bonus (u:gradebook--number properties (format "gradebook_bonus_%s" name)))
	       (leaves (u:gradebook--leaves tree))
	       (mine (if (equal name "final")
			 assignments
		       (seq-filter (lambda (a) (member (plist-get a :subdivision) leaves))
				   assignments)))
	       (evaluated (mapcar (lambda (child) (u:gradebook--evaluate class child mine))
				  children))
	       (`(,grade . ,components)
		(if children
		    (let ((counted (seq-filter (lambda (child)
						 (and (plist-get child :grade)
						      (not (plist-get child :exempt))))
					       evaluated)))
		      (list (and counted
				 (> (apply #'+ (mapcar (lambda (c) (plist-get c :weight)) counted)) 0)
				 (/ (apply #'+ (mapcar (lambda (c) (* (plist-get c :weight)
								      (u:gradebook--combinable
								       (plist-get c :grade))))
						       counted))
				    (apply #'+ (mapcar (lambda (c) (plist-get c :weight)) counted))))))
		  (u:gradebook--leaf class name mine))))
    (list :name name :weight weight :exempt exempt :bonus bonus
	  :grade (and grade (+ grade (or bonus 0)))
	  :components components :children evaluated)))

(defun u:gradebook-grade (class)
  "evaluated subdivision tree for CLASS (see u:gradebook--evaluate)"
  (let* ((tree (u:gradebook--tree class))
	 (leaves (u:gradebook--leaves tree))
	 (assignments (plist-get class :assignments)))
    ;; with no subdivisions, "final" is the only leaf and takes everything
    (u:gradebook--evaluate class tree
			   (if (equal leaves '("final"))
			       assignments
			     (seq-filter (lambda (a) (member (plist-get a :subdivision) leaves))
					 assignments)))))

(defun u:gradebook-problems (class)
  "assignments of CLASS that can't be counted, as (ASSIGNMENT . REASON)"
  (let* ((leaves (u:gradebook--leaves (u:gradebook--tree class)))
	 (components (mapcar #'car (u:gradebook--components class))))
    (cl-loop for a in (plist-get class :assignments)
	     for reason = (cond ((null (plist-get a :max)) "no gradebook_max_points")
				((and (not (equal leaves '("final")))
				      (not (member (plist-get a :subdivision) leaves)))
				 (format "subdivision %S isn't one of %s"
					 (plist-get a :subdivision) (string-join leaves " ")))
				((and components
				      (not (member (plist-get a :component) components)))
				 (format "component %S isn't one of %s"
					 (plist-get a :component) (string-join components " "))))
	     when reason collect (cons a reason))))

;;;; reports

(defun u:gradebook--letter (grade)
  (if grade
      (cdr (seq-find (lambda (step) (>= grade (car step))) u:gradebook-letter-scale))
    ""))

(defun u:gradebook--format (grade)
  (if grade (format "%.2f" grade) "--"))

(defun u:gradebook--percent (weight)
  (format "%g%%" (/ (round (* weight 1000)) 10.0)))

(defun u:gradebook--link (item)
  "an org link to the heading ITEM (class or assignment) came from"
  (let ((marker (plist-get item :marker)))
    (format "[[file:%s::%d][%s]]"
	    (buffer-file-name (marker-buffer marker))
	    (with-current-buffer (marker-buffer marker)
	      (org-with-wide-buffer (line-number-at-pos marker)))
	    (replace-regexp-in-string "[][]" "" (plist-get item :name)))))

(defun u:gradebook--describe (node depth)
  "insert NODE of an evaluated tree as a nested list"
  (unless (= depth 0)
    (insert (make-string (* 2 (1- depth)) ?\s)
	    (format "- %s (%s): %s"
		    (plist-get node :name)
		    (u:gradebook--percent (plist-get node :weight))
		    (cond ((plist-get node :exempt) "exempt")
			  (t (u:gradebook--format (plist-get node :grade))))))
    (when (plist-get node :bonus)
      (insert (format " (incl. %+g bonus)" (plist-get node :bonus))))
    (when-let ((rows (plist-get node :components)))
      (when (car (car rows))
	(insert " -- "
		(mapconcat (lambda (row)
			     (format "%s %.2f (%g/%g)" (nth 0 row) (nth 2 row)
				     (nth 3 row) (nth 4 row)))
			   rows ", "))))
    (insert "\n"))
  (dolist (child (plist-get node :children))
    (u:gradebook--describe child (1+ depth))))

(defun u:gradebook--show (title thunk)
  "show a report titled TITLE, whose body THUNK inserts"
  (with-current-buffer (get-buffer-create u:gradebook-buffer)
    (let ((inhibit-read-only t))
      (erase-buffer)
      (org-mode)
      (insert "#+title: " title "\n")
      (insert (format-time-string "as of %Y-%m-%d %H:%M\n\n"))
      (funcall thunk)
      (goto-char (point-min))
      (org-table-map-tables #'org-table-align t)
      (read-only-mode 1))
    (pop-to-buffer (current-buffer))))

(defun u:gradebook-overview ()
  "show the current grade of every class that has gradebook data"
  (interactive)
  (let ((classes (seq-filter #'u:gradebook-class-has-data-p (u:gradebook-classes))))
    (unless classes
      (user-error "no :@class: heading has gradebook properties or :@assignment:s"))
    (u:gradebook--show
     "gradebook"
     (lambda ()
       (insert "| class | grade | letter | breakdown | graded |\n|-\n")
       (dolist (class classes)
	 (let* ((result (u:gradebook-grade class))
		(assignments (plist-get class :assignments)))
	   (insert (format "| %s | %s | %s | %s | %d/%d |\n"
			   (u:gradebook--link class)
			   (u:gradebook--format (plist-get result :grade))
			   (u:gradebook--letter (plist-get result :grade))
			   (mapconcat (lambda (child)
					(format "%s %s" (plist-get child :name)
						(if (plist-get child :exempt) "exempt"
						  (u:gradebook--format (plist-get child :grade)))))
				      (plist-get result :children) ", ")
			   (seq-count #'u:gradebook--graded-p assignments)
			   (length assignments)))))
       (let ((problems (mapcan #'u:gradebook-problems classes)))
	 (when problems
	   (insert (format "\n%d assignment(s) can't be counted; see M-x u:gradebook-class\n"
			   (length problems)))))))))

(defun u:gradebook--read-class ()
  "the class at point, or one picked from the list"
  (let* ((classes (u:gradebook-classes))
	 (here (and (derived-mode-p 'org-mode)
		    (save-excursion
		      (or (and (org-at-heading-p)
			       (member "@class" (org-get-tags nil t))
			       (point-marker))
			  (u:gradebook--owning-class-marker)))))
	 (default (seq-find (lambda (class) (equal (plist-get class :marker) here))
			    classes)))
    (or (and default (not current-prefix-arg) default)
	(let ((name (completing-read "Class: " (mapcar (lambda (c) (plist-get c :name)) classes)
				     nil t)))
	  (seq-find (lambda (class) (equal (plist-get class :name) name)) classes)))))

(defun u:gradebook-class (class)
  "show the grade of CLASS, its subdivisions and every assignment.
inside a class it shows that one; with a prefix argument, or anywhere
else, it asks."
  (interactive (list (u:gradebook--read-class)))
  (let ((result (u:gradebook-grade class))
	(problems (u:gradebook-problems class)))
    (u:gradebook--show
     (plist-get class :name)
     (lambda ()
       (insert (format "* %s: %s %s\n"
		       (u:gradebook--link class)
		       (u:gradebook--format (plist-get result :grade))
		       (u:gradebook--letter (plist-get result :grade))))
       (u:gradebook--describe result 0)
       (insert "\n* assignments\n"
	       "| subdivision | component | assignment | points | max | % |\n|-\n")
       (dolist (a (sort (copy-sequence (plist-get class :assignments))
			(lambda (a b) (string< (or (plist-get a :subdivision) "")
					       (or (plist-get b :subdivision) "")))))
	 (insert (format "| %s | %s | %s | %s | %s | %s |\n"
			 (or (plist-get a :subdivision) "")
			 (or (plist-get a :component) "")
			 (u:gradebook--link a)
			 (cond ((plist-get a :exempt) "exempt")
			       ((plist-get a :awarded) (format "%g" (plist-get a :awarded)))
			       (t ""))
			 (if (plist-get a :max) (format "%g" (plist-get a :max)) "")
			 (if (u:gradebook--graded-p a)
			     (format "%.1f" (* 100.0 (/ (plist-get a :awarded)
							(float (plist-get a :max)))))
			   ""))))
       (when problems
	 (insert "\n* not counted\n")
	 (dolist (problem problems)
	   (insert (format "- %s: %s\n" (u:gradebook--link (car problem)) (cdr problem)))))))))

;;;; entering grades

(defun u:gradebook-set-assignment ()
  "tag the heading at point :@assignment: and fill in its gradebook properties"
  (interactive)
  (unless (derived-mode-p 'org-mode)
    (user-error "not in an org buffer"))
  (org-back-to-heading t)
  (let* ((owner (u:gradebook--owning-class-marker))
	 (class (and owner (org-with-point-at owner (u:gradebook--class-at-point))))
	 (leaves (and class (u:gradebook--leaves (u:gradebook--tree class))))
	 (components (and class (mapcar #'car (u:gradebook--components class))))
	 (ask (lambda (property prompt choices)
		(let* ((old (org-entry-get nil property))
		       (new (if choices
				(completing-read prompt choices nil nil nil nil old)
			      (read-string prompt nil nil old))))
		  (if (string-blank-p new)
		      (org-entry-delete nil property)
		    (org-entry-put nil property new))))))
    (org-toggle-tag "@assignment" 'on)
    (unless (equal leaves '("final"))
      (funcall ask "gradebook_assignment_subdivision" "Subdivision: " leaves))
    (when components
      (funcall ask "gradebook_assignment_component" "Component: " components))
    (funcall ask "gradebook_max_points" "Max points: " nil)
    (funcall ask "gradebook_points_awarded" "Points awarded (blank if ungraded): " nil)))

(global-set-key (kbd "C-c g") #'u:gradebook-overview)
(global-set-key (kbd "C-c G") #'u:gradebook-class)

(provide 'u-gradebook)
