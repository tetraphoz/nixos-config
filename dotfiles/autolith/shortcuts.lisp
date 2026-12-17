(in-package #:autolith)

(setf *terminal-placeholder* "F1: menú · /: buscar · !cmd: terminal · Ctrl-G: cola · Ctrl-Y/T: voz ES/EN")

;; Only exact aliases can run. Everything else, including paths, is ordinary input.
(defparameter *desk-shortcuts*
  '(("/queue" "Mensajes pendientes · Ctrl-G" :queue)
    ("/usage" "Consumo y límites · Ctrl-O" "(usage)")
    ("/model" "Modelo · Ctrl-Q" :model)
    ("/effort" "Esfuerzo · Ctrl-R" :effort)
    ("/git" "Git: estado y rama" "(shell.run :command \"git status --short --branch\")")
    ("/diff" "Git: resumen de cambios preparados y sin preparar" "(shell.run :command \"git diff --stat && git diff --cached --stat\")")
    ("/facts" "Memoria y fuentes" :facts)
    ("/procedures" "Procedimientos guardados" "(procedures)")
    ("/agenda" "Agenda de Autolith" "(agenda)")
    ("/context" "Desglose del contexto" "(context)")
    ("/resume" "Abrir conversación" "(open)")
    ("/settings" "Preferencias" "(settings)")
    ("/help" "Atajos · !cmd para terminal · Ctrl-Y/T para voz ES/EN" "(help :keybinds)")))

(defun desk-shortcut (text)
  (when (stringp text)
    (if (equal text "/") :menu (third (assoc text *desk-shortcuts* :test #'equal)))))

(defun desk-menu (view)
  (multiple-value-bind (status id)
      (channel-view-pick
       view (list :kind :picker :title "Autolith · elige una acción · Esc para volver"
                  :content (list :search-p t
                                 :choices (loop for (id label) in *desk-shortcuts*
                                                collect (list :id id :label (format nil "~A   ~A" id label))))))
    (when (eq status :result) (desk-shortcut id))))

(defun desk-run (view action)
  (when (eq action :menu) (setf action (desk-menu view)))
  (case action
    (:queue (pending-panel-open view))
    (:model (channel-view-pick-model view))
    (:effort (channel-view-pick-effort view))
    (:facts (channel-view-facts view))
    (otherwise (when (stringp action) (input-port-apply view :command action)))))
