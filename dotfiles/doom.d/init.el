;;; init.el -*- lexical-binding: t; -*-

(doom! :input
       ;; chinese
       ;; japanese

       :completion
       ;; (company +childframe) ; the ultimate code completion backend
       (corfu
        +orderless
        +dabbrev
        +icons)
       (vertico
        +childframe
        +icons)
       ;; helm                  ; the *other* search engine for love and life
       ;; ido                   ; the other *other* search engine...
       ;; (ivy                 ; a search engine for love and life

       :ui
       ;; deft                  ; notational velocity for Emacs
       doom                    ; what makes DOOM look the way it does
       dashboard               ; a nifty splash screen for Emacs
       ;; doom-quit             ; DOOM quit-message prompts when you quit Emacs
       ;; fill-column            ; a `fill-column' indicator
       hl-todo                 ; highlight TODO/FIXME/NOTE/DEPRECATED/HACK/REVIEW
       ;; hydra
       ;; indent-guides         ; highlighted indent columns
       minimap                 ; show a map of the code on the side
       modeline
       nav-flash               ; blink cursor line after big motions
       neotree                 ; a project drawer, like NERDTree for vim
       ophints                 ; highlight the region an operation acts on
       (popup                  ; tame sudden yet inevitable temporary windows
        +all
        +defaults)
       ligatures
       ;; tabs                  ; a tab bar for Emacs
       treemacs                 ; a project drawer, like neotree but cooler
       unicode                 ; extended unicode support for various languages
       ;; vc-gutter             ; vcs diff in the fringe
       ;; vi-tilde-fringe       ; fringe tildes to mark beyond EOB
       window-select           ; visually switch windows
       ;; +switch-windows)
       workspaces              ; tab emulation, persistence & separate workspaces
       zen                     ; distraction-free coding or writing
       ;; smooth-scroll        ; built-in pixel scrolling + momentum in config.el

       :editor
       (evil +everywhere)      ; come to the dark side, we have cookies
       file-templates          ; auto-snippets for empty files
       fold                    ; (nigh) universal code folding
       (format
        +lsp
        +onsave)               ; automated prettiness
       ;; god                   ; run Emacs commands without modifier keys
       lispy                   ; vim for lisp, for people who don't like vim
       multiple-cursors        ; editing in many places at once
       ;; objed                 ; text object editing for the innocent
       ;; (parinfer
       ;;  +rust                ; turn lisp into python, sort of
       ;; rotate-text           ; cycle region at point between text candidates
       snippets                ; my elves. They type so I don't have to
       word-wrap               ; soft wrapping with language-aware indent

       :emacs
       (dired                   ; making dired pretty [functional]
        +dirvish
        +icons)
       electric                ; smarter, keyword-based electric-indent
       ibuffer                 ; interactive buffer management
       undo                    ; persistent, smarter undo for your inevitable mistakes
       vc                      ; version-control and Emacs, sitting in a tree

       :term
       ;; eshell                  ; the elisp shell that works everywhere
       ;; shell                 ; simple shell REPL for Emacs
       ;; term                  ; basic terminal emulator for Emacs
       ghostel
                                        ; the best terminal emulation in Emacs

       :checkers
       (syntax                 ; tasing you for every semicolon you forget
        +flymake
        +childframe)
       ;; (spell                ; tasing you for misspelling mispeling
       ;;  +flyspell
       ;;  +hunspell)
       grammar                 ; tasing grammar mistake every you make

       :tools
       (collab
        +tunnel)
       llm
       ;; ansible
       (debugger
        +lsp)                  ; FIXME stepping through code, to help you add bugs
       direnv
       docker
       editorconfig            ; let someone else argue about tabs vs spaces
       ;; ein                   ; tame Jupyter notebooks with emacs
       tree-sitter
       (eval +overlay)          ; run code, run (also, repls)
       ;; gist                  ; interacting with github gists
       (lookup
        +dictionary
        +offline
        +docsets)               ; navigate your code and its documentation
       (lsp
        +eglot)
       ;; macos                 ; MacOS-specific commands
       magit
       make                    ; run make tasks from Emacs
       (pass
        +auth)                  ; password manager for nerds
       pdf                     ; pdf enhancements
       prodigy                 ; FIXME managing external services & code builders
       ;; rgb                   ; creating color strings
       (terraform
        +lsp)                   ; infrastructure as code
       tmux                    ; an API for interacting with tmux
       upload                  ; map local to remote projects via ssh/ftp

       :os
       tty                     ; improve the terminal Emacs experience

       :lang
       (beancount
        +lsp)
       ;; agda                  ; types of types of types of types...
       (cc                      ; C/C++/Obj-C madness
        +tree-sitter
        +lsp)
       qt
       (clojure
        +lsp)                  ; java with a lisp
       common-lisp             ; if you've seen one lisp, you've seen them all
       ;; coq                   ; proofs-as-programs
       ;; crystal               ; ruby at the speed of c
       (csharp
        +dotnet
        +lsp
        +tree-sitter)           ; unity, .NET, and mono shenanigans
       data                    ; config/data formats
       ;; (dart +flutter)       ; paint ui and not much else
       elixir                  ; erlang done right
       ;; elm                   ; care for a cup of TEA?
       emacs-lisp              ; drown in parentheses
       ;; erlang                ; an elegant language for a more civilized age
       (ess
        +tree-sitter)           ; emacs speaks statistics
       ;; faust                 ; dsp, but you get to keep your soul
       ;; fsharp                ; ML stands for Microsoft's F#
       ;; fstar                 ; (dependent) types and (monadic) effects and Z3
       ;; gdscript              ; the language you waited for
       (go +lsp
           +tree-sitter)        ; the hipster dialect
       (haskell +lsp
                +tree-sitter)    ; a language that's lazier than I am
       ;; hy                    ; readability of scheme w/ speed of python
       ;; idris                 ;
       (json +lsp
             +tree-sitter)       ; At least it ain't XML
       (java
        +lsp
        +tree-sitter)           ; the poster child for carpal tunnel syndrome
       (javascript
        +lsp
        +tree-sitter)           ; all(hope(abandon(ye(who(enter(here))))))
       julia                   ; a better, faster MATLAB
       (kotlin +lsp
               +tree-sitter)     ; a better, slicker Java(Script)
       (latex                   ; writing papers in Emacs has never been so fun
        +lsp
        +cdlatex
        +fold)
       ;; lean
       ;; factor
       ledger                  ; an accounting system in Emacs
       ;; lua                   ; one-based indices? one-based indices
       markdown                ; writing docs for people to ignore
       ;; nim                   ; python + lisp at the speed of c
       (nix
        +lsp
        +tree-sitter)           ; I hereby declare "nix geht mehr!"
       ;; ocaml                 ; an objective camel
       (org                     ; organize your plain life in plain text
        +roam
        +gnuplot
        +pandoc
        +noter
        +dragndrop
        +pomodoro
        +pretty
        +crypt
        +journal)
       (php                    ; perl's insecure younger brother
        +lsp)
       ;; plantuml              ; diagrams for confusing people more
       ;; purescript            ; javascript, but functional
       (python                  ; beautiful is better than ugly
        +lsp
        +uv
        +tree-sitter)
       ;; qt                    ; the 'cutest' gui framework ever
       (racket
        +lsp
        +xp)                   ; a DSL for DSLs
       ;; raku                  ; the artist formerly known as perl6
       rest                    ; ReST client for Emacs
       ;; rst                   ; ReST in peace
       ;; (ruby +rails)         ; 1.step {|n| p "#{n}"}
       (rust
        +lsp
        +tree-sitter)           ; Fe2O3.unwrap().unwrap().unwrap().unwrap()
       ;; scala                 ; java, but good
       (scheme                  ; a fully conniving family of lisps
        +mit)
       (sh
        +fish
        +lsp)                  ; she sells {ba,z,fi}sh shells on the C xor
       ;; sml
       ;; solidity              ; do you need a blockchain? No.
       ;; swift                 ; who asked for emoji variables?
       ;; terra                 ; Earth and Moon in alignment for performance.
       (web
        +lsp
        +tree-sitter)
       (yaml +lsp
             +tree-sitter)       ; JSON, but readable

       :email
       ;; (mu4e +gmail)
       ;; notmuch
       ;; (wanderlust +gmail)

       :app
       calendar
       everywhere
       irc                     ; how neckbeards socialize
       emms
       (rss +org)              ; an RSS reader
       ;; twitter               ; twitter client https://twitter.com/vnought

       :config
       ;; literate
       (default +bindings))
