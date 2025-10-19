;; title: cleaning-supply-monitor
;; version: 1.0.0
;; summary: Monitor stain remover levels, product expiration, and coordinate safe disposal of used materials
;; description: Real-time monitoring system for cleaning supply levels, expiration tracking,
;;              automated reorder processes, and safe disposal coordination

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-SUPPLY-NOT-FOUND (err u201))
(define-constant ERR-INVALID-QUANTITY (err u202))
(define-constant ERR-EXPIRED-PRODUCT (err u203))
(define-constant ERR-INSUFFICIENT-SUPPLY (err u204))
(define-constant ERR-DISPOSAL-REQUIRED (err u205))
(define-constant ERR-INVALID-THRESHOLD (err u206))
(define-constant ERR-REORDER-PENDING (err u207))
(define-constant ERR-SUPPLIER-NOT-FOUND (err u208))
(define-constant ERR-INVALID-EXPIRY (err u209))
(define-constant ERR-BATCH-NOT-FOUND (err u210))

;; Supply level thresholds
(define-constant CRITICAL-LEVEL u10) ;; 10%
(define-constant LOW-LEVEL u25) ;; 25%
(define-constant REORDER-LEVEL u30) ;; 30%
(define-constant FULL-LEVEL u100) ;; 100%

;; Alert priorities
(define-constant PRIORITY-LOW u1)
(define-constant PRIORITY-MEDIUM u2)
(define-constant PRIORITY-HIGH u3)
(define-constant PRIORITY-CRITICAL u4)

;; Data Variables
(define-data-var next-batch-id uint u1)
(define-data-var total-suppliers uint u0)
(define-data-var disposal-facility principal CONTRACT-OWNER)
(define-data-var emergency-supplier principal CONTRACT-OWNER)
(define-data-var auto-reorder-enabled bool true)
(define-data-var global-safety-threshold uint u15) ;; 15%

;; Data Maps

;; Supply inventory tracking with batch information
(define-map supply-inventory
  { station-id: uint, product-id: (string-ascii 32) }
  {
    current-level: uint,
    max-capacity: uint,
    minimum-threshold: uint,
    reorder-threshold: uint,
    unit-cost: uint,
    total-value: uint,
    last-updated: uint,
    consumption-rate: uint, ;; units per day
    predicted-depletion: uint, ;; timestamp
    quality-grade: uint ;; 1-100 scale
  }
)

;; Product batch tracking for expiration management
(define-map product-batches
  { batch-id: uint }
  {
    product-id: (string-ascii 32),
    station-id: uint,
    manufacturer: (string-ascii 64),
    production-date: uint,
    expiry-date: uint,
    quantity: uint,
    remaining-quantity: uint,
    batch-number: (string-ascii 32),
    quality-status: uint, ;; 1=good, 2=degraded, 3=expired
    disposal-date: (optional uint),
    cost-per-unit: uint,
    safety-certification: bool
  }
)

;; Supplier information and performance
(define-map suppliers
  { supplier-id: (string-ascii 32) }
  {
    name: (string-ascii 64),
    contact-info: (string-ascii 128),
    reliability-score: uint, ;; 1-100
    average-delivery-time: uint, ;; days
    product-categories: (list 10 (string-ascii 32)),
    pricing-tier: uint, ;; 1=premium, 2=standard, 3=budget
    certification-level: uint,
    emergency-contact: bool,
    total-orders: uint,
    successful-deliveries: uint
  }
)

;; Reorder requests and automation
(define-map reorder-requests
  { request-id: uint }
  {
    station-id: uint,
    product-id: (string-ascii 32),
    requested-quantity: uint,
    supplier-id: (string-ascii 32),
    urgency-level: uint,
    estimated-cost: uint,
    request-date: uint,
    expected-delivery: uint,
    status: uint, ;; 1=pending, 2=approved, 3=shipped, 4=delivered, 5=cancelled
    approval-required: bool
  }
)

;; Disposal tracking for expired/used materials
(define-map disposal-records
  { disposal-id: uint }
  {
    station-id: uint,
    product-id: (string-ascii 32),
    batch-id: uint,
    disposal-reason: uint, ;; 1=expired, 2=contaminated, 3=damaged, 4=recalled
    quantity-disposed: uint,
    disposal-date: uint,
    disposal-method: (string-ascii 64),
    disposal-facility: principal,
    environmental-impact: uint,
    disposal-cost: uint,
    certification-required: bool
  }
)

;; Alert system for monitoring
(define-map supply-alerts
  { alert-id: uint }
  {
    station-id: uint,
    product-id: (string-ascii 32),
    alert-type: uint, ;; 1=low-stock, 2=expiring, 3=expired, 4=quality-issue
    priority: uint,
    message: (string-utf8 256),
    created-date: uint,
    resolved: bool,
    resolved-date: (optional uint),
    action-taken: (optional (string-utf8 128))
  }
)

;; Quality monitoring and testing results
(define-map quality-tests
  { test-id: uint }
  {
    batch-id: uint,
    test-date: uint,
    ph-level: uint, ;; multiplied by 100 for precision
    viscosity: uint,
    effectiveness-score: uint, ;; 1-100
    contamination-level: uint,
    temperature-stability: bool,
    chemical-composition: (string-ascii 128),
    test-facility: (string-ascii 64),
    certification-valid: bool
  }
)

;; Public Functions

;; Update supply levels for real-time monitoring
(define-public (update-supply-level
    (station-id uint)
    (product-id (string-ascii 32))
    (new-level uint)
    (consumption-since-last uint)
  )
  (let (
    (current-supply (default-to 
      { current-level: u0, max-capacity: u100, minimum-threshold: u15, reorder-threshold: u30, 
        unit-cost: u1000, total-value: u0, last-updated: u0, consumption-rate: u5, 
        predicted-depletion: u0, quality-grade: u95 }
      (map-get? supply-inventory { station-id: station-id, product-id: product-id })
    ))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (asserts! (and (>= new-level u0) (<= new-level (get max-capacity current-supply))) ERR-INVALID-QUANTITY)
    
    ;; Calculate new consumption rate
    (let (
      (time-diff (- current-time (get last-updated current-supply)))
      (new-consumption-rate (if (> time-diff u0) (/ consumption-since-last (/ time-diff u86400)) (get consumption-rate current-supply)))
      (predicted-depletion (if (> new-consumption-rate u0) (+ current-time (* (/ new-level new-consumption-rate) u86400)) u0))
    )
      ;; Update supply inventory
      (map-set supply-inventory
        { station-id: station-id, product-id: product-id }
        {
          current-level: new-level,
          max-capacity: (get max-capacity current-supply),
          minimum-threshold: (get minimum-threshold current-supply),
          reorder-threshold: (get reorder-threshold current-supply),
          unit-cost: (get unit-cost current-supply),
          total-value: (* new-level (get unit-cost current-supply)),
          last-updated: current-time,
          consumption-rate: new-consumption-rate,
          predicted-depletion: predicted-depletion,
          quality-grade: (get quality-grade current-supply)
        }
      )
      
      ;; Check and create alerts if needed
      (if (<= new-level (get reorder-threshold current-supply))
        (is-ok (create-supply-alert station-id product-id u1 PRIORITY-MEDIUM u"Supply level below reorder threshold"))
        true
      )
      
      (if (<= new-level (get minimum-threshold current-supply))
        (is-ok (create-supply-alert station-id product-id u1 PRIORITY-HIGH u"Supply level critically low"))
        true
      )
      
      (ok true)
    )
  )
)

;; Add new product batch with expiration tracking
(define-public (add-product-batch
    (product-id (string-ascii 32))
    (station-id uint)
    (manufacturer (string-ascii 64))
    (production-date uint)
    (expiry-date uint)
    (quantity uint)
    (batch-number (string-ascii 32))
    (cost-per-unit uint)
  )
  (let (
    (batch-id (var-get next-batch-id))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (asserts! (> quantity u0) ERR-INVALID-QUANTITY)
    (asserts! (> expiry-date current-time) ERR-INVALID-EXPIRY)
    (asserts! (> expiry-date production-date) ERR-INVALID-EXPIRY)
    
    (map-set product-batches
      { batch-id: batch-id }
      {
        product-id: product-id,
        station-id: station-id,
        manufacturer: manufacturer,
        production-date: production-date,
        expiry-date: expiry-date,
        quantity: quantity,
        remaining-quantity: quantity,
        batch-number: batch-number,
        quality-status: u1, ;; good
        disposal-date: none,
        cost-per-unit: cost-per-unit,
        safety-certification: true
      }
    )
    
    (var-set next-batch-id (+ batch-id u1))
    
    ;; Create alert if batch expires soon (within 30 days)
    (if (< (- expiry-date current-time) (* u86400 u30))
      (is-ok (create-supply-alert station-id product-id u2 PRIORITY-MEDIUM u"Product batch expiring within 30 days"))
      true
    )
    
    (ok batch-id)
  )
)

;; Register supplier information
(define-public (register-supplier
    (supplier-id (string-ascii 32))
    (name (string-ascii 64))
    (contact-info (string-ascii 128))
    (product-categories (list 10 (string-ascii 32)))
    (pricing-tier uint)
    (emergency-contact bool)
  )
  (begin
    (asserts! (and (>= pricing-tier u1) (<= pricing-tier u3)) ERR-INVALID-THRESHOLD)
    
    (map-set suppliers
      { supplier-id: supplier-id }
      {
        name: name,
        contact-info: contact-info,
        reliability-score: u85, ;; default score
        average-delivery-time: u7, ;; 7 days default
        product-categories: product-categories,
        pricing-tier: pricing-tier,
        certification-level: u95,
        emergency-contact: emergency-contact,
        total-orders: u0,
        successful-deliveries: u0
      }
    )
    
    (var-set total-suppliers (+ (var-get total-suppliers) u1))
    (ok true)
  )
)

;; Create automated reorder request
(define-public (create-reorder-request
    (station-id uint)
    (product-id (string-ascii 32))
    (requested-quantity uint)
    (supplier-id (string-ascii 32))
    (urgency-level uint)
  )
  (let (
    (request-id (var-get next-batch-id)) ;; reuse counter
    (supplier-data (unwrap! (map-get? suppliers { supplier-id: supplier-id }) ERR-SUPPLIER-NOT-FOUND))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (asserts! (> requested-quantity u0) ERR-INVALID-QUANTITY)
    (asserts! (and (>= urgency-level u1) (<= urgency-level u4)) ERR-INVALID-THRESHOLD)
    
    (let (
      (estimated-cost (* requested-quantity u1000)) ;; simplified cost calculation
      (expected-delivery (+ current-time (* (get average-delivery-time supplier-data) u86400)))
    )
      (map-set reorder-requests
        { request-id: request-id }
        {
          station-id: station-id,
          product-id: product-id,
          requested-quantity: requested-quantity,
          supplier-id: supplier-id,
          urgency-level: urgency-level,
          estimated-cost: estimated-cost,
          request-date: current-time,
          expected-delivery: expected-delivery,
          status: u1, ;; pending
          approval-required: (>= urgency-level u3)
        }
      )
      
      (var-set next-batch-id (+ request-id u1))
      (ok request-id)
    )
  )
)

;; Schedule disposal for expired or contaminated products
(define-public (schedule-disposal
    (station-id uint)
    (product-id (string-ascii 32))
    (batch-id uint)
    (disposal-reason uint)
    (quantity-disposed uint)
    (disposal-method (string-ascii 64))
  )
  (let (
    (disposal-id (var-get next-batch-id)) ;; reuse counter
    (batch-data (unwrap! (map-get? product-batches { batch-id: batch-id }) ERR-BATCH-NOT-FOUND))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (asserts! (> quantity-disposed u0) ERR-INVALID-QUANTITY)
    (asserts! (<= quantity-disposed (get remaining-quantity batch-data)) ERR-INSUFFICIENT-SUPPLY)
    (asserts! (and (>= disposal-reason u1) (<= disposal-reason u4)) ERR-INVALID-THRESHOLD)
    
    ;; Update batch remaining quantity
    (map-set product-batches
      { batch-id: batch-id }
      (merge batch-data { 
        remaining-quantity: (- (get remaining-quantity batch-data) quantity-disposed),
        disposal-date: (some current-time)
      })
    )
    
    ;; Create disposal record
    (map-set disposal-records
      { disposal-id: disposal-id }
      {
        station-id: station-id,
        product-id: product-id,
        batch-id: batch-id,
        disposal-reason: disposal-reason,
        quantity-disposed: quantity-disposed,
        disposal-date: current-time,
        disposal-method: disposal-method,
        disposal-facility: (var-get disposal-facility),
        environmental-impact: (* quantity-disposed u10), ;; simplified calculation
        disposal-cost: (* quantity-disposed u50), ;; simplified cost
        certification-required: (or (is-eq disposal-reason u2) (is-eq disposal-reason u4))
      }
    )
    
    (var-set next-batch-id (+ disposal-id u1))
    (ok disposal-id)
  )
)

;; Private helper function to create alerts
(define-private (create-supply-alert
    (station-id uint)
    (product-id (string-ascii 32))
    (alert-type uint)
    (priority uint)
    (message (string-utf8 256))
  )
  (let (
    (alert-id (var-get next-batch-id)) ;; reuse counter
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (map-set supply-alerts
      { alert-id: alert-id }
      {
        station-id: station-id,
        product-id: product-id,
        alert-type: alert-type,
        priority: priority,
        message: message,
        created-date: current-time,
        resolved: false,
        resolved-date: none,
        action-taken: none
      }
    )
    (var-set next-batch-id (+ alert-id u1))
    (ok alert-id)
  )
)

;; Read-only Functions

;; Get supply inventory information
(define-read-only (get-supply-inventory (station-id uint) (product-id (string-ascii 32)))
  (map-get? supply-inventory { station-id: station-id, product-id: product-id })
)

;; Get product batch information
(define-read-only (get-product-batch (batch-id uint))
  (map-get? product-batches { batch-id: batch-id })
)

;; Get supplier information
(define-read-only (get-supplier-info (supplier-id (string-ascii 32)))
  (map-get? suppliers { supplier-id: supplier-id })
)

;; Get reorder request details
(define-read-only (get-reorder-request (request-id uint))
  (map-get? reorder-requests { request-id: request-id })
)

;; Get disposal record
(define-read-only (get-disposal-record (disposal-id uint))
  (map-get? disposal-records { disposal-id: disposal-id })
)

;; Get supply alert information
(define-read-only (get-supply-alert (alert-id uint))
  (map-get? supply-alerts { alert-id: alert-id })
)

;; Check if product is expired
(define-read-only (is-product-expired (batch-id uint))
  (let (
    (batch-data (unwrap! (map-get? product-batches { batch-id: batch-id }) (err u0)))
    (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
  )
    (ok (> current-time (get expiry-date batch-data)))
  )
)

;; Get critical supply alerts for a station
(define-read-only (get-station-critical-alerts (station-id uint))
  ;; Simplified implementation - would need more complex logic for full functionality
  (ok true)
)

;; Calculate total inventory value for a station
(define-read-only (calculate-inventory-value (station-id uint) (product-id (string-ascii 32)))
  (let (
    (supply-data (unwrap! (map-get? supply-inventory { station-id: station-id, product-id: product-id }) (err u0)))
  )
    (ok (get total-value supply-data))
  )
)

;; Get next batch ID counter
(define-read-only (get-next-batch-id)
  (var-get next-batch-id)
)

