(in-package #:autolith)

;; Keep the transcript focused on answers, commands and their outcomes.
(when *configuration*
  (when (config :reasoning-traces-p) (setf (config :reasoning-traces-p) nil))
  (unless (config :turn-timestamps-p) (setf (config :turn-timestamps-p) t)))

(load (merge-pathnames "server.lisp" *load-truename*) :verbose nil :print nil)

;; Read on demand. Pi alone owns and rotates its OAuth refresh token.
(defun pi-login (provider kind)
  (let ((path (merge-pathnames ".pi/agent/auth.json" (user-homedir-pathname))))
    (when (probe-file path)
      (let ((entry (json-get (read-json-file-with-retry path) provider)))
        (when (and (json-object-p entry) (equal (json-get entry "type") kind))
          (values entry path))))))

(defmethod credential-source-load :around ((source api-key-credential-source))
  (or (call-next-method)
      (when (equal (api-key-credential-source-provider-name source) "openai-api")
        (multiple-value-bind (entry path) (pi-login "openai" "api_key")
          (let ((key (and entry (json-get entry "key"))))
            (when (and (stringp key) (uiop:string-prefix-p "sk-" key))
              (make-instance 'oauth-credentials :access-token key
                             :refresh-token nil :id-token nil :expires-at nil
                             :account-id "api-key/openai-api" :source-path path)))))))

(defmethod credential-manager-load :around ((manager chatgpt-credential-manager))
  ;; Avoid the Codex bootstrap importer, which persists a stale token copy.
  (unless (probe-file (credential-source-pathname (credential-manager-primary-source manager)))
    (multiple-value-bind (entry path) (pi-login "openai-codex" "oauth")
      (let ((token (and entry (json-get entry "access")))
            (account (and entry (json-get entry "accountId"))))
        (when (and (non-empty-string-p token) (non-empty-string-p account))
          (return-from credential-manager-load
            (credential-manager-accept-account
             manager (make-instance 'oauth-credentials :access-token token
                                    :refresh-token nil :id-token nil
                                    :account-id account :expires-at (jwt-expiration token)
                                    :source-path path)))))))
  (call-next-method))
