;; weather-based-motivation-inverter
;; Generates scientifically plausible excuses based on weather conditions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-temperature (err u101))
(define-constant err-excuse-not-found (err u102))
(define-constant err-invalid-condition (err u103))
(define-constant err-already-exists (err u104))

;; Temperature thresholds
(define-constant temp-too-cold u32)
(define-constant temp-too-hot u85)
(define-constant temp-perfect-low u65)
(define-constant temp-perfect-high u75)

;; Data Variables
(define-data-var excuse-counter uint u0)
(define-data-var total-excuses-generated uint u0)

;; Data Maps
(define-map excuses
  { excuse-id: uint }
  {
    user: principal,
    temperature: uint,
    condition: (string-ascii 50),
    excuse-text: (string-utf8 500),
    validity-score: uint,
    timestamp: uint,
    used-count: uint
  }
)

(define-map user-excuse-history
  { user: principal }
  {
    total-excuses: uint,
    last-excuse-id: uint,
    favorite-condition: (string-ascii 50),
    total-validity-score: uint
  }
)

(define-map weather-conditions
  { condition-name: (string-ascii 50) }
  {
    base-validity: uint,
    excuse-template: (string-utf8 200),
    is-active: bool
  }
)

;; Initialize default weather conditions
(map-set weather-conditions
  { condition-name: "too-hot" }
  {
    base-validity: u95,
    excuse-template: u"Heat exhaustion is a legitimate medical concern that requires indoor climate control",
    is-active: true
  }
)

(map-set weather-conditions
  { condition-name: "too-cold" }
  {
    base-validity: u90,
    excuse-template: u"Hypothermia risk assessment indicates postponement of outdoor activity",
    is-active: true
  }
)

(map-set weather-conditions
  { condition-name: "perfect" }
  {
    base-validity: u88,
    excuse-template: u"Suspiciously ideal conditions suggest fitness influencer propaganda",
    is-active: true
  }
)

(map-set weather-conditions
  { condition-name: "rainy" }
  {
    base-validity: u92,
    excuse-template: u"Moisture exposure increases slip hazard probability exponentially",
    is-active: true
  }
)

(map-set weather-conditions
  { condition-name: "windy" }
  {
    base-validity: u85,
    excuse-template: u"Aerodynamic resistance factors compromise workout efficiency metrics",
    is-active: true
  }
)

;; Private Functions
(define-private (calculate-validity-score (temperature uint) (condition (string-ascii 50)))
  (let
    (
      (base-score (default-to u50 (get base-validity (map-get? weather-conditions { condition-name: condition }))))
      (temp-modifier (if (<= temperature temp-too-cold)
                         u10
                         (if (>= temperature temp-too-hot)
                             u10
                             (if (and (>= temperature temp-perfect-low) (<= temperature temp-perfect-high))
                                 u8
                                 u5))))
    )
    (+ base-score temp-modifier)
  )
)

(define-private (is-valid-temperature (temp uint))
  (and (>= temp u0) (<= temp u150))
)

(define-private (get-condition-template (condition (string-ascii 50)))
  (default-to u"Standard meteorological analysis suggests workout deferral"
              (get excuse-template (map-get? weather-conditions { condition-name: condition })))
)

;; Read-only Functions
(define-read-only (get-excuse (excuse-id uint))
  (ok (map-get? excuses { excuse-id: excuse-id }))
)

(define-read-only (get-user-history (user principal))
  (ok (map-get? user-excuse-history { user: user }))
)

(define-read-only (get-excuse-count)
  (ok (var-get excuse-counter))
)

(define-read-only (get-total-excuses-generated)
  (ok (var-get total-excuses-generated))
)

(define-read-only (get-weather-condition-info (condition (string-ascii 50)))
  (ok (map-get? weather-conditions { condition-name: condition }))
)

(define-read-only (is-excuse-valid (excuse-id uint))
  (match (map-get? excuses { excuse-id: excuse-id })
    excuse-data (ok (>= (get validity-score excuse-data) u75))
    (err err-excuse-not-found)
  )
)

(define-read-only (calculate-excuse-validity (temperature uint) (condition (string-ascii 50)))
  (ok (calculate-validity-score temperature condition))
)

;; Public Functions
(define-public (record-excuse (temperature uint) (condition (string-ascii 50)) (custom-text (string-utf8 500)))
  (let
    (
      (new-id (+ (var-get excuse-counter) u1))
      (validity (calculate-validity-score temperature condition))
      (current-history (default-to
                         { total-excuses: u0, last-excuse-id: u0, favorite-condition: condition, total-validity-score: u0 }
                         (map-get? user-excuse-history { user: tx-sender })))
    )
    (asserts! (is-valid-temperature temperature) err-invalid-temperature)
    (asserts! (is-some (map-get? weather-conditions { condition-name: condition })) err-invalid-condition)
    
    (map-set excuses
      { excuse-id: new-id }
      {
        user: tx-sender,
        temperature: temperature,
        condition: condition,
        excuse-text: custom-text,
        validity-score: validity,
        timestamp: stacks-block-height,
        used-count: u0
      }
    )
    
    (map-set user-excuse-history
      { user: tx-sender }
      {
        total-excuses: (+ (get total-excuses current-history) u1),
        last-excuse-id: new-id,
        favorite-condition: condition,
        total-validity-score: (+ (get total-validity-score current-history) validity)
      }
    )
    
    (var-set excuse-counter new-id)
    (var-set total-excuses-generated (+ (var-get total-excuses-generated) u1))
    (ok new-id)
  )
)

(define-public (use-excuse (excuse-id uint))
  (let
    (
      (excuse-data (unwrap! (map-get? excuses { excuse-id: excuse-id }) (err err-excuse-not-found)))
    )
    (try! (if (is-eq (get user excuse-data) tx-sender) (ok true) (err err-owner-only)))
    (map-set excuses
      { excuse-id: excuse-id }
      (merge excuse-data { used-count: (+ (get used-count excuse-data) u1) })
    )
    (ok true)
  )
)

(define-public (add-weather-condition (condition (string-ascii 50)) (validity uint) (template (string-utf8 200)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? weather-conditions { condition-name: condition })) err-already-exists)
    (ok (map-set weather-conditions
      { condition-name: condition }
      {
        base-validity: validity,
        excuse-template: template,
        is-active: true
      }
    ))
  )
)

(define-public (toggle-condition-status (condition (string-ascii 50)))
  (let
    (
      (condition-data (unwrap! (map-get? weather-conditions { condition-name: condition }) (err err-invalid-condition)))
    )
    (try! (if (is-eq tx-sender contract-owner) (ok true) (err err-owner-only)))
    (ok (map-set weather-conditions
      { condition-name: condition }
      (merge condition-data { is-active: (not (get is-active condition-data)) })
    ))
  )
)

(define-public (get-user-average-validity (user principal))
  (match (map-get? user-excuse-history { user: user })
    history
      (if (> (get total-excuses history) u0)
          (ok (/ (get total-validity-score history) (get total-excuses history)))
          (ok u0))
    (ok u0)
  )
)

