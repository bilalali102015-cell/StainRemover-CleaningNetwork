;; title: stain-remover-registry
;; version: 1.0.0
;; summary: Track stain removal stations with product inventory, applicator condition, and usage instructions
;; description: Comprehensive registry for managing stain removal stations with real-time monitoring
;;              of product inventory, applicator condition tracking, and detailed usage instructions

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-STATION-NOT-FOUND (err u101))
(define-constant ERR-STATION-EXISTS (err u102))
(define-constant ERR-INVALID-CAPACITY (err u103))
(define-constant ERR-INVALID-COORDINATES (err u104))
(define-constant ERR-PRODUCT-NOT-FOUND (err u105))
(define-constant ERR-INSUFFICIENT-INVENTORY (err u106))
(define-constant ERR-APPLICATOR-MALFUNCTION (err u107))
(define-constant ERR-MAINTENANCE-REQUIRED (err u108))
(define-constant ERR-INVALID-RATING (err u109))
(define-constant ERR-STATION-OFFLINE (err u110))

;; Station status constants
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-MAINTENANCE u2)
(define-constant STATUS-OFFLINE u3)
(define-constant STATUS-EMERGENCY u4)

;; Data Variables
(define-data-var next-station-id uint u1)
(define-data-var total-stations uint u0)
(define-data-var emergency-contact principal CONTRACT-OWNER)
(define-data-var maintenance-threshold uint u10) ;; percentage
(define-data-var max-station-capacity uint u1000)

;; Data Maps
;; Station registry with comprehensive information
(define-map stations
  { station-id: uint }
  {
    owner: principal,
    name: (string-ascii 64),
    location: { latitude: int, longitude: int },
    capacity: uint,
    status: uint,
    installation-date: uint,
    last-maintenance: uint,
    total-usage: uint,
    rating: uint, ;; out of 100
    operational-hours: uint,
    energy-efficient: bool
  }
)

;; Product inventory tracking
(define-map station-inventory
  { station-id: uint, product-type: (string-ascii 32) }
  {
    current-level: uint,
    max-capacity: uint,
    expiry-date: uint,
    manufacturer: (string-ascii 64),
    safety-rating: uint,
    fabric-compatibility: (string-ascii 128),
    last-refill: uint,
    usage-rate: uint
  }
)

;; Applicator condition monitoring
(define-map applicator-status
  { station-id: uint, applicator-type: (string-ascii 32) }
  {
    condition: uint, ;; 1-100 scale
    last-calibration: uint,
    maintenance-cycles: uint,
    precision-level: uint,
    operational-status: bool,
    error-codes: (list 10 uint),
    temperature-range: { min: int, max: int },
    pressure-settings: uint
  }
)

;; Usage instructions and protocols
(define-map usage-instructions
  { station-id: uint, fabric-type: (string-ascii 32) }
  {
    treatment-steps: (string-utf8 512),
    recommended-products: (list 5 (string-ascii 32)),
    temperature-setting: uint,
    pressure-level: uint,
    treatment-duration: uint,
    safety-warnings: (string-utf8 256),
    success-rate: uint,
    alternative-methods: (string-utf8 256)
  }
)

;; Station performance metrics
(define-map station-metrics
  { station-id: uint }
  {
    daily-usage: uint,
    weekly-usage: uint,
    monthly-usage: uint,
    success-rate: uint,
    customer-satisfaction: uint,
    energy-consumption: uint,
    maintenance-cost: uint,
    revenue-generated: uint
  }
)

;; Emergency protocols
(define-map emergency-protocols
  { station-id: uint }
  {
    emergency-shutdown: bool,
    backup-systems: bool,
    emergency-contacts: (list 3 principal),
    response-time: uint,
    evacuation-procedure: (string-utf8 256),
    incident-log: (list 10 uint)
  }
)

;; Public Functions

;; Register a new stain removal station
(define-public (register-station 
    (name (string-ascii 64))
    (latitude int)
    (longitude int)
    (capacity uint)
    (energy-efficient bool)
  )
  (let (
    (station-id (var-get next-station-id))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (asserts! (> capacity u0) ERR-INVALID-CAPACITY)
    (asserts! (<= capacity (var-get max-station-capacity)) ERR-INVALID-CAPACITY)
    (asserts! (and (>= latitude -900000000) (<= latitude 900000000)) ERR-INVALID-COORDINATES)
    (asserts! (and (>= longitude -1800000000) (<= longitude 1800000000)) ERR-INVALID-COORDINATES)
    
    ;; Create station entry
    (map-set stations
      { station-id: station-id }
      {
        owner: tx-sender,
        name: name,
        location: { latitude: latitude, longitude: longitude },
        capacity: capacity,
        status: STATUS-ACTIVE,
        installation-date: current-time,
        last-maintenance: current-time,
        total-usage: u0,
        rating: u85, ;; default rating
        operational-hours: u0,
        energy-efficient: energy-efficient
      }
    )
    
    ;; Initialize station metrics
    (map-set station-metrics
      { station-id: station-id }
      {
        daily-usage: u0,
        weekly-usage: u0,
        monthly-usage: u0,
        success-rate: u95,
        customer-satisfaction: u80,
        energy-consumption: u0,
        maintenance-cost: u0,
        revenue-generated: u0
      }
    )
    
    ;; Initialize emergency protocols
    (map-set emergency-protocols
      { station-id: station-id }
      {
        emergency-shutdown: false,
        backup-systems: true,
        emergency-contacts: (list tx-sender),
        response-time: u300, ;; 5 minutes in seconds
        evacuation-procedure: u"Standard evacuation procedure applies",
        incident-log: (list)
      }
    )
    
    (var-set next-station-id (+ station-id u1))
    (var-set total-stations (+ (var-get total-stations) u1))
    (ok station-id)
  )
)

;; Add product inventory to station
(define-public (add-inventory
    (station-id uint)
    (product-type (string-ascii 32))
    (current-level uint)
    (max-capacity uint)
    (expiry-date uint)
    (manufacturer (string-ascii 64))
    (fabric-compatibility (string-ascii 128))
  )
  (let (
    (station-data (unwrap! (map-get? stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
  )
    (asserts! (is-eq (get owner station-data) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (<= current-level max-capacity) ERR-INVALID-CAPACITY)
    
    (map-set station-inventory
      { station-id: station-id, product-type: product-type }
      {
        current-level: current-level,
        max-capacity: max-capacity,
        expiry-date: expiry-date,
        manufacturer: manufacturer,
        safety-rating: u95,
        fabric-compatibility: fabric-compatibility,
        last-refill: (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))),
        usage-rate: u5 ;; default 5% per day
      }
    )
    (ok true)
  )
)

;; Update applicator status
(define-public (update-applicator-status
    (station-id uint)
    (applicator-type (string-ascii 32))
    (condition uint)
    (pressure-settings uint)
    (operational-status bool)
  )
  (let (
    (station-data (unwrap! (map-get? stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
  )
    (asserts! (is-eq (get owner station-data) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (and (>= condition u0) (<= condition u100)) ERR-INVALID-RATING)
    
    (map-set applicator-status
      { station-id: station-id, applicator-type: applicator-type }
      {
        condition: condition,
        last-calibration: (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))),
        maintenance-cycles: (default-to u0 (get maintenance-cycles (map-get? applicator-status { station-id: station-id, applicator-type: applicator-type }))),
        precision-level: (if operational-status u95 u0),
        operational-status: operational-status,
        error-codes: (list),
        temperature-range: { min: 15, max: 85 },
        pressure-settings: pressure-settings
      }
    )
    (ok true)
  )
)

;; Add usage instructions for fabric type
(define-public (add-usage-instructions
    (station-id uint)
    (fabric-type (string-ascii 32))
    (treatment-steps (string-utf8 512))
    (temperature-setting uint)
    (treatment-duration uint)
    (safety-warnings (string-utf8 256))
  )
  (let (
    (station-data (unwrap! (map-get? stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
  )
    (asserts! (is-eq (get owner station-data) tx-sender) ERR-UNAUTHORIZED)
    
    (map-set usage-instructions
      { station-id: station-id, fabric-type: fabric-type }
      {
        treatment-steps: treatment-steps,
        recommended-products: (list "general-cleaner" "stain-remover" "fabric-softener"),
        temperature-setting: temperature-setting,
        pressure-level: u50,
        treatment-duration: treatment-duration,
        safety-warnings: safety-warnings,
        success-rate: u90,
        alternative-methods: u"Alternative cleaning methods available upon request"
      }
    )
    (ok true)
  )
)

;; Update station status
(define-public (update-station-status (station-id uint) (new-status uint))
  (let (
    (station-data (unwrap! (map-get? stations { station-id: station-id }) ERR-STATION-NOT-FOUND))
  )
    (asserts! (is-eq (get owner station-data) tx-sender) ERR-UNAUTHORIZED)
    (asserts! (and (>= new-status u1) (<= new-status u4)) ERR-INVALID-RATING)
    
    (map-set stations
      { station-id: station-id }
      (merge station-data { status: new-status })
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get station information
(define-read-only (get-station-info (station-id uint))
  (map-get? stations { station-id: station-id })
)

;; Get station inventory
(define-read-only (get-station-inventory (station-id uint) (product-type (string-ascii 32)))
  (map-get? station-inventory { station-id: station-id, product-type: product-type })
)

;; Get applicator status
(define-read-only (get-applicator-status (station-id uint) (applicator-type (string-ascii 32)))
  (map-get? applicator-status { station-id: station-id, applicator-type: applicator-type })
)

;; Get usage instructions
(define-read-only (get-usage-instructions (station-id uint) (fabric-type (string-ascii 32)))
  (map-get? usage-instructions { station-id: station-id, fabric-type: fabric-type })
)

;; Get station metrics
(define-read-only (get-station-metrics (station-id uint))
  (map-get? station-metrics { station-id: station-id })
)

;; Get total number of stations
(define-read-only (get-total-stations)
  (var-get total-stations)
)

;; Check if station needs maintenance
(define-read-only (needs-maintenance (station-id uint))
  (let (
    (station-data (unwrap! (map-get? stations { station-id: station-id }) (err u0)))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    (last-maintenance (get last-maintenance station-data))
  )
    (ok (> (- current-time last-maintenance) (* u86400 u30))) ;; 30 days
  )
)

;; Get emergency protocols
(define-read-only (get-emergency-protocols (station-id uint))
  (map-get? emergency-protocols { station-id: station-id })
)

