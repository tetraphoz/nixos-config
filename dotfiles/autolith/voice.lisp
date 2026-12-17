;; Shared by the terminal client and Emacs. Load in the caller's package.

;; EasyEffects can redirect an untargeted stream to the built-in mic.
(defparameter *dictation-source*
  "alsa_input.usb-Burr-Brown_from_TI_USB_Audio_CODEC-00.analog-stereo-input")

(defun dictation-model (language)
  (or (probe-file #p"@model@")
      (probe-file (merge-pathnames ".cache/autolith/ggml-small-q5_1.bin" (user-homedir-pathname)))
      (and (equal language "en")
           (probe-file (merge-pathnames ".cache/autolith/ggml-base.en.bin" (user-homedir-pathname))))
      (probe-file (merge-pathnames ".cache/autolith/ggml-base.bin" (user-homedir-pathname)))))

(defun dictation-denoise (source dest)
  "Remove low rumble and attenuate steady background noise before decoding."
  (let ((ffmpeg (or (uiop:getenvp "FFMPEG")
                    (probe-file #p"@ffmpeg@")
                    "ffmpeg")))
    (zerop (nth-value 2
             (uiop:run-program
             (list "@timeout@" "10" (namestring ffmpeg) "-nostdin" "-v" "error" "-y"
                    "-i" (namestring source) "-af"
                    "highpass=f=75,afftdn=nr=10:nf=-45:tn=1:gs=5,apad=pad_dur=0.2"
                    "-ac" "1" "-ar" "16000" "-c:a" "pcm_s16le" (namestring dest))
              :ignore-error-status t :error-output nil)))))

(defun dictation-decode (wav model language)
  (let* ((cli (or (uiop:getenvp "WHISPER_CLI")
                  (probe-file #p"@whisper@")
                  "whisper-cli"))
         ;; Mono 16 kHz s16: for clips under 10 s, encode only 12 s instead of 30.
         (short-p (with-open-file (file wav :element-type '(unsigned-byte 8))
                    (< (file-length file) (* 10 16000 2))))
         (text (uiop:run-program
                (list "@timeout@" "120" (namestring cli) "-ng" "-np" "-nt" "-t" "6"
                      "-ac" (if short-p "600" "0") "-l" language
                      "-m" (namestring model) "-f" (namestring wav))
                :output :string :error-output nil :external-format :utf-8)))
    (let ((words (uiop:split-string text :separator '(#\Space #\Tab #\Newline #\Return))))
      (format nil "~{~A~^ ~}" (remove "" words :test #'equal)))))

(defun dictation-transcribe (wav model language)
  (uiop:with-temporary-file (:pathname clean :type "wav" :directory (uiop:pathname-directory-pathname wav))
    (let ((filtered (dictation-denoise wav clean)))
      (values (dictation-decode (if filtered clean wav) model language) filtered))))

(defun dictation-speech-p (text)
  (not (member text '("" "[Música]" "(Música)" "[Music]" "(Music)" "♪") :test #'string-equal)))

(defun dictation-start-recorder (wav)
  (sb-ext:run-program
   "@timeout@" (list "-k" "2" "-s" "INT" "120" "@recorder@"
                     "--target" *dictation-source*
                     "--rate=16000" "--channels=1" "--channel-map=FL" "--format=s16"
                     "-P" "{ stream.dont-remix = true node.dont-move = true node.dont-fallback = true node.dont-reconnect = true }"
                     (namestring wav))
   :search t :wait nil :input nil :output nil :error nil))

(defun dictation-check-recording (process wav stopped)
  (let ((code (sb-ext:process-exit-code process)))
    ;; pw-record 1.6.6 can exit 1 after writing a complete WAV on SIGINT.
    (unless (and (eq :exited (sb-ext:process-status process))
                 (or (member code '(0 124 130)) (and stopped (eql code 1))))
      (error "PipeWire recording failed (~A ~A)." (sb-ext:process-status process) code)))
  (when (< (with-open-file (file wav :element-type '(unsigned-byte 8)) (file-length file)) 8000)
    (error "Recording too short. Try again.")))
