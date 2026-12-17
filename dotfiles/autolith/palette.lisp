(in-package #:autolith)

(defun wal-read-colors (&optional (path (merge-pathnames ".cache/wal/colors" (user-homedir-pathname))))
  "Read only Pywal's plain 16-color palette, never its shell or wallpaper metadata."
  (handler-case
      (with-open-file (stream path :if-does-not-exist nil :external-format :ascii)
        (when (and stream (<= (file-length stream) 160))
          (let ((colors (uiop:slurp-stream-lines stream)))
            (when (and (= (length colors) 16)
                       (every (lambda (s)
                                (and (= (length s) 7) (char= (char s 0) #\#)
                                     (every (lambda (c) (digit-char-p c 16)) (subseq s 1))))
                              colors))
              colors))))
    (error () nil)))

(defun wal-blend (a b fraction)
  (format nil "#~{~2,'0X~}"
          (mapcar (lambda (x y) (round (+ x (* fraction (- y x)))))
                  (color-value (hex-color a)) (color-value (hex-color b)))))

(defun wal-luminance (hex)
  (loop for byte in (color-value (hex-color hex))
        for weight in '(0.2126 0.7152 0.0722)
        for x = (/ byte 255.0)
        sum (* weight (if (<= x 0.04045) (/ x 12.92) (expt (/ (+ x 0.055) 1.055) 2.4)))))

(defun wal-theme (colors)
  "Use the built-in semantic styles with Pywal colors legible on the status bar."
  (let* ((canvas (first colors))
         (ink (eighth colors))
         (bar (wal-blend canvas ink 1/10))
         (base (+ 0.05 (wal-luminance bar))))
    (flet ((legible (color)
             (loop for step from 0 to 10
                   for tone = (wal-blend color ink (/ step 10))
                   for lum = (+ 0.05 (wal-luminance tone))
                   when (>= (/ (max lum base) (min lum base)) 4.5) return tone)))
      (when (legible ink)
        (let ((*almighty-palette*
                (pairlis '(:ink :soft :accent :accent-soft :accent-light :secondary :safe :danger
                           :canvas :canvas-darker)
                         (append (mapcar #'legible (mapcar (lambda (i) (nth i colors))
                                                          '(7 8 5 3 15 6 2 1)))
                                 (list canvas bar))))
              (*almighty-gradient* (mapcar #'legible (subseq colors 1 7))))
          ;; Boot artwork dispatches on the two built-in names only.
          (make-terminal-theme :name :autolith :style-table (terminal-style-table-almighty)
                               :foreground (hex-color ink) :background (hex-color canvas)))))))

(defun wal-refresh (&optional ui)
  "Overlay the default theme for this client only. Keep the current theme on bad input."
  (when (eq :autolith (terminal-theme-name *terminal-theme*))
    (let* ((colors (wal-read-colors))
           (theme (and colors (wal-theme colors))))
      (when theme
        (let ((*terminal-themes* (cons theme *terminal-themes*)))
          (if ui (terminal-ui-set-theme ui :autolith) (terminal-theme-install :autolith)))))))

(defmethod terminal-ui-dispatch-event :before
    ((ui terminal-ui) (port channel-view) (event (eql :clear-screen)))
  (wal-refresh ui))

(wal-refresh)
