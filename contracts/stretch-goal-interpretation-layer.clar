;; stretch-goal-interpretation-layer
;; Maps ambitious fitness goals to achievable metaphorical equivalents

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-goal-not-found (err u201))
(define-constant err-already-completed (err u202))
(define-constant err-invalid-goal (err u203))
(define-constant err-interpretation-exists (err u204))

;; Data Variables
(define-data-var goal-counter uint u0)
(define-data-var total-interpretations uint u0)
(define-data-var total-completions uint u0)

;; Data Maps
(define-map fitness-goals
  { goal-id: uint }
  {
    user: principal,
    original-goal: (string-utf8 500),
    interpreted-goal: (string-utf8 500),
    interpretation-score: uint,
    created-at: uint,
    completed-at: (optional uint),
    is-completed: bool,
    difficulty-reduction: uint
  }
)

(define-map user-statistics
  { user: principal }
  {
    total-goals: uint,
    completed-goals: uint,
    average-difficulty-reduction: uint,
    favorite-interpretation: (string-utf8 500),
    total-score: uint
  }
)

(define-map interpretation-templates
  { template-id: uint }
  {
    original-pattern: (string-utf8 200),
    interpreted-pattern: (string-utf8 200),
    reduction-factor: uint,
    usage-count: uint,
    is-active: bool
  }
)

;; Initialize default interpretation templates
(map-set interpretation-templates
  { template-id: u1 }
  {
    original-pattern: u"run 5k",
    interpreted-pattern: u"stretch wrists while scrolling",
    reduction-factor: u95,
    usage-count: u0,
    is-active: true
  }
)

(map-set interpretation-templates
  { template-id: u2 }
  {
    original-pattern: u"daily workout",
    interpreted-pattern: u"daily thoughts about working out",
    reduction-factor: u98,
    usage-count: u0,
    is-active: true
  }
)

(map-set interpretation-templates
  { template-id: u3 }
  {
    original-pattern: u"gym session",
    interpreted-pattern: u"consider gym membership benefits",
    reduction-factor: u99,
    usage-count: u0,
    is-active: true
  }
)

(map-set interpretation-templates
  { template-id: u4 }
  {
    original-pattern: u"strength training",
    interpreted-pattern: u"carry grocery bags to car",
    reduction-factor: u92,
    usage-count: u0,
    is-active: true
  }
)

(map-set interpretation-templates
  { template-id: u5 }
  {
    original-pattern: u"morning jog",
    interpreted-pattern: u"walk to kitchen for breakfast",
    reduction-factor: u94,
    usage-count: u0,
    is-active: true
  }
)

;; Private Functions
(define-private (calculate-interpretation-score (difficulty-reduction uint))
  (if (>= difficulty-reduction u95)
      u100
      (if (>= difficulty-reduction u90)
          u90
          (if (>= difficulty-reduction u80)
              u80
              u70)))
)

(define-private (is-valid-goal-text (text (string-utf8 500)))
  (> (len text) u0)
)

(define-private (update-template-usage (template-id uint))
  (match (map-get? interpretation-templates { template-id: template-id })
    template-data
      (map-set interpretation-templates
        { template-id: template-id }
        (merge template-data { usage-count: (+ (get usage-count template-data) u1) })
      )
    false
  )
)

;; Read-only Functions
(define-read-only (get-goal (goal-id uint))
  (ok (map-get? fitness-goals { goal-id: goal-id }))
)

(define-read-only (get-user-statistics (user principal))
  (ok (map-get? user-statistics { user: user }))
)

(define-read-only (get-interpretation-template (template-id uint))
  (ok (map-get? interpretation-templates { template-id: template-id }))
)

(define-read-only (get-goal-count)
  (ok (var-get goal-counter))
)

(define-read-only (get-total-interpretations)
  (ok (var-get total-interpretations))
)

(define-read-only (get-total-completions)
  (ok (var-get total-completions))
)

(define-read-only (is-goal-completed (goal-id uint))
  (match (map-get? fitness-goals { goal-id: goal-id })
    goal-data (ok (get is-completed goal-data))
    (err err-goal-not-found)
  )
)

(define-read-only (get-user-completion-rate (user principal))
  (match (map-get? user-statistics { user: user })
    stats
      (if (> (get total-goals stats) u0)
          (ok (/ (* (get completed-goals stats) u100) (get total-goals stats)))
          (ok u0))
    (ok u0)
  )
)

;; Public Functions
(define-public (register-goal (original (string-utf8 500)) (interpreted (string-utf8 500)) (reduction uint))
  (let
    (
      (new-id (+ (var-get goal-counter) u1))
      (score (calculate-interpretation-score reduction))
      (current-stats (default-to
                       { total-goals: u0, completed-goals: u0, average-difficulty-reduction: u0, favorite-interpretation: interpreted, total-score: u0 }
                       (map-get? user-statistics { user: tx-sender })))
    )
    (asserts! (is-valid-goal-text original) err-invalid-goal)
    (asserts! (is-valid-goal-text interpreted) err-invalid-goal)
    
    (map-set fitness-goals
      { goal-id: new-id }
      {
        user: tx-sender,
        original-goal: original,
        interpreted-goal: interpreted,
        interpretation-score: score,
        created-at: stacks-block-height,
        completed-at: none,
        is-completed: false,
        difficulty-reduction: reduction
      }
    )
    
    (map-set user-statistics
      { user: tx-sender }
      {
        total-goals: (+ (get total-goals current-stats) u1),
        completed-goals: (get completed-goals current-stats),
        average-difficulty-reduction: (/ (+ (* (get average-difficulty-reduction current-stats) (get total-goals current-stats)) reduction) (+ (get total-goals current-stats) u1)),
        favorite-interpretation: interpreted,
        total-score: (+ (get total-score current-stats) score)
      }
    )
    
    (var-set goal-counter new-id)
    (var-set total-interpretations (+ (var-get total-interpretations) u1))
    (ok new-id)
  )
)

(define-public (complete-goal (goal-id uint))
  (let
    (
      (goal-data (unwrap! (map-get? fitness-goals { goal-id: goal-id }) (err err-goal-not-found)))
      (current-stats (unwrap! (map-get? user-statistics { user: (get user goal-data) }) (err err-goal-not-found)))
    )
    (try! (if (is-eq (get user goal-data) tx-sender) (ok true) (err err-owner-only)))
    (try! (if (not (get is-completed goal-data)) (ok true) (err err-already-completed)))
    
    (map-set fitness-goals
      { goal-id: goal-id }
      (merge goal-data { 
        is-completed: true,
        completed-at: (some stacks-block-height)
      })
    )
    
    (map-set user-statistics
      { user: tx-sender }
      (merge current-stats {
        completed-goals: (+ (get completed-goals current-stats) u1)
      })
    )
    
    (var-set total-completions (+ (var-get total-completions) u1))
    (ok true)
  )
)

(define-public (add-interpretation-template (original (string-utf8 200)) (interpreted (string-utf8 200)) (reduction uint))
  (let
    (
      (new-id (+ (var-get goal-counter) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (ok (map-set interpretation-templates
      { template-id: new-id }
      {
        original-pattern: original,
        interpreted-pattern: interpreted,
        reduction-factor: reduction,
        usage-count: u0,
        is-active: true
      }
    ))
  )
)

(define-public (toggle-template-status (template-id uint))
  (let
    (
      (template-data (unwrap! (map-get? interpretation-templates { template-id: template-id }) (err err-goal-not-found)))
    )
    (try! (if (is-eq tx-sender contract-owner) (ok true) (err err-owner-only)))
    (ok (map-set interpretation-templates
      { template-id: template-id }
      (merge template-data { is-active: (not (get is-active template-data)) })
    ))
  )
)

(define-public (use-template (template-id uint) (custom-original (string-utf8 500)))
  (match (map-get? interpretation-templates { template-id: template-id })
    template-data
      (if (get is-active template-data)
        (begin
          (update-template-usage template-id)
          (register-goal 
            custom-original
            (get interpreted-pattern template-data)
            (get reduction-factor template-data)
          )
        )
        (err u203)
      )
    (err u201)
  )
)

(define-public (get-user-achievement-level (user principal))
  (match (map-get? user-statistics { user: user })
    stats
      (let
        (
          (completion-rate (if (> (get total-goals stats) u0)
                               (/ (* (get completed-goals stats) u100) (get total-goals stats))
                               u0))
          (achievement-level (if (>= completion-rate u90)
                                 u"Legendary Excuse Artist"
                                 (if (>= completion-rate u75)
                                     u"Master Reinterpreter"
                                     (if (>= completion-rate u50)
                                         u"Skilled Rationalizer"
                                         u"Aspiring Avoider"))))
        )
        (ok achievement-level)
      )
    (ok u"Newcomer")
  )
)

