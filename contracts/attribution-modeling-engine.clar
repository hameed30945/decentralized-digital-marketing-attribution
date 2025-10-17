;; Attribution Modeling Engine Smart Contract
;; Tracks customer journeys, performs attribution modeling, and measures campaign effectiveness

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-insufficient-balance (err u104))

;; Data Variables
(define-data-var journey-id-nonce uint u0)
(define-data-var campaign-id-nonce uint u0)
(define-data-var total-conversions uint u0)
(define-data-var total-revenue uint u0)

;; Data Maps

;; Customer Journey Structure
(define-map customer-journeys 
  { journey-id: uint }
  {
    customer-id: (string-ascii 64),
    touchpoints: (list 10 { channel: (string-ascii 32), timestamp: uint, value: uint }),
    conversion-status: bool,
    conversion-value: uint,
    attribution-model: (string-ascii 32),
    created-at: uint
  }
)

;; Campaign Performance Data
(define-map campaigns
  { campaign-id: uint }
  {
    name: (string-ascii 64),
    channel: (string-ascii 32),
    budget: uint,
    spent: uint,
    conversions: uint,
    revenue: uint,
    cost-per-acquisition: uint,
    return-on-ad-spend: uint,
    attribution-weight: uint,
    active: bool,
    created-at: uint
  }
)

;; Touchpoint Attribution Weights
(define-map attribution-weights
  { model: (string-ascii 32), position: uint }
  { weight: uint }
)

;; Channel Performance Metrics
(define-map channel-metrics
  { channel: (string-ascii 32) }
  {
    total-touchpoints: uint,
    conversions: uint,
    revenue: uint,
    cost: uint,
    conversion-rate: uint,
    efficiency-score: uint
  }
)

;; Customer Lifetime Value
(define-map customer-ltv
  { customer-id: (string-ascii 64) }
  {
    total-value: uint,
    journey-count: uint,
    avg-order-value: uint,
    first-touch-channel: (string-ascii 32),
    last-touch-channel: (string-ascii 32)
  }
)

;; Helper Functions

;; Generate next journey ID
(define-private (get-next-journey-id)
  (let ((current-id (var-get journey-id-nonce)))
    (var-set journey-id-nonce (+ current-id u1))
    current-id
  )
)

;; Generate next campaign ID
(define-private (get-next-campaign-id)
  (let ((current-id (var-get campaign-id-nonce)))
    (var-set campaign-id-nonce (+ current-id u1))
    current-id
  )
)

;; Calculate attribution weight based on model and position
(define-private (calculate-attribution-weight (model (string-ascii 32)) (position uint) (total-touchpoints uint))
  (if (is-eq model "first-touch")
    (if (is-eq position u0) u100 u0)
    (if (is-eq model "last-touch")
      (if (is-eq position (- total-touchpoints u1)) u100 u0)
      (if (is-eq model "linear")
        (/ u100 total-touchpoints)
        (if (is-eq model "time-decay")
          (+ u10 (* u15 position))
          u25  ;; default multi-touch equal weight
        )
      )
    )
  )
)

;; Update channel metrics
(define-private (update-channel-metrics (channel (string-ascii 32)) (revenue uint) (cost uint))
  (let (
    (current-metrics (default-to 
      { total-touchpoints: u0, conversions: u0, revenue: u0, cost: u0, conversion-rate: u0, efficiency-score: u0 }
      (map-get? channel-metrics { channel: channel })
    ))
  )
    (let (
      (new-touchpoints (+ (get total-touchpoints current-metrics) u1))
      (new-conversions (+ (get conversions current-metrics) u1))
      (new-revenue (+ (get revenue current-metrics) revenue))
      (new-cost (+ (get cost current-metrics) cost))
    )
      (let (
        (new-conversion-rate (if (> new-touchpoints u0) (/ (* new-conversions u100) new-touchpoints) u0))
        (new-efficiency-score (if (> new-cost u0) (/ new-revenue new-cost) u0))
      )
        (map-set channel-metrics 
          { channel: channel }
          {
            total-touchpoints: new-touchpoints,
            conversions: new-conversions,
            revenue: new-revenue,
            cost: new-cost,
            conversion-rate: new-conversion-rate,
            efficiency-score: new-efficiency-score
          }
        )
      )
    )
  )
)

;; Public Functions

;; Register a new customer journey
(define-public (register-customer-journey 
  (customer-id (string-ascii 64))
  (touchpoints (list 10 { channel: (string-ascii 32), timestamp: uint, value: uint }))
  (conversion-status bool)
  (conversion-value uint)
  (attribution-model (string-ascii 32))
)
  (let ((journey-id (get-next-journey-id)))
    (map-set customer-journeys
      { journey-id: journey-id }
      {
        customer-id: customer-id,
        touchpoints: touchpoints,
        conversion-status: conversion-status,
        conversion-value: conversion-value,
        attribution-model: attribution-model,
        created-at: block-height
      }
    )
    (if conversion-status
      (begin
        (var-set total-conversions (+ (var-get total-conversions) u1))
        (var-set total-revenue (+ (var-get total-revenue) conversion-value))
        ;; Update customer LTV
        (update-customer-ltv customer-id conversion-value touchpoints)
      )
      true
    )
    (ok journey-id)
  )
)

;; Create a new marketing campaign
(define-public (create-campaign
  (name (string-ascii 64))
  (channel (string-ascii 32))
  (budget uint)
)
  (let ((campaign-id (get-next-campaign-id)))
    (map-set campaigns
      { campaign-id: campaign-id }
      {
        name: name,
        channel: channel,
        budget: budget,
        spent: u0,
        conversions: u0,
        revenue: u0,
        cost-per-acquisition: u0,
        return-on-ad-spend: u0,
        attribution-weight: u100,
        active: true,
        created-at: block-height
      }
    )
    (ok campaign-id)
  )
)

;; Update campaign performance
(define-public (update-campaign-performance
  (campaign-id uint)
  (spent uint)
  (conversions uint)
  (revenue uint)
)
  (match (map-get? campaigns { campaign-id: campaign-id })
    campaign
    (let (
      (new-spent (+ (get spent campaign) spent))
      (new-conversions (+ (get conversions campaign) conversions))
      (new-revenue (+ (get revenue campaign) revenue))
      (cost-per-acquisition (if (> new-conversions u0) (/ new-spent new-conversions) u0))
      (return-on-ad-spend (if (> new-spent u0) (/ new-revenue new-spent) u0))
    )
      (map-set campaigns
        { campaign-id: campaign-id }
        (merge campaign {
          spent: new-spent,
          conversions: new-conversions,
          revenue: new-revenue,
          cost-per-acquisition: cost-per-acquisition,
          return-on-ad-spend: return-on-ad-spend
        })
      )
      (update-channel-metrics (get channel campaign) revenue spent)
      (ok true)
    )
    err-not-found
  )
)

;; Set attribution model weights
(define-public (set-attribution-weights
  (model (string-ascii 32))
  (weights (list 10 { position: uint, weight: uint }))
)
  (begin
    (map set-weight-for-position weights)
    (ok true)
  )
)

;; Helper function to set individual weight
(define-private (set-weight-for-position (weight-data { position: uint, weight: uint }))
  (map-set attribution-weights
    { model: "custom", position: (get position weight-data) }
    { weight: (get weight weight-data) }
  )
)

;; Update customer lifetime value
(define-private (update-customer-ltv 
  (customer-id (string-ascii 64))
  (order-value uint)
  (touchpoints (list 10 { channel: (string-ascii 32), timestamp: uint, value: uint }))
)
  (let (
    (current-ltv (default-to
      { total-value: u0, journey-count: u0, avg-order-value: u0, first-touch-channel: "", last-touch-channel: "" }
      (map-get? customer-ltv { customer-id: customer-id })
    ))
    (first-channel (default-to "" (get channel (element-at touchpoints u0))))
    (last-channel (default-to "" (get channel (element-at touchpoints (- (len touchpoints) u1)))))
  )
    (let (
      (new-total-value (+ (get total-value current-ltv) order-value))
      (new-journey-count (+ (get journey-count current-ltv) u1))
      (new-avg-order-value (/ new-total-value new-journey-count))
    )
      (map-set customer-ltv
        { customer-id: customer-id }
        {
          total-value: new-total-value,
          journey-count: new-journey-count,
          avg-order-value: new-avg-order-value,
          first-touch-channel: (if (is-eq (get journey-count current-ltv) u0) first-channel (get first-touch-channel current-ltv)),
          last-touch-channel: last-channel
        }
      )
    )
  )
)

;; Read-only functions

;; Get customer journey by ID
(define-read-only (get-customer-journey (journey-id uint))
  (map-get? customer-journeys { journey-id: journey-id })
)

;; Get campaign by ID
(define-read-only (get-campaign (campaign-id uint))
  (map-get? campaigns { campaign-id: campaign-id })
)

;; Get channel metrics
(define-read-only (get-channel-metrics (channel (string-ascii 32)))
  (map-get? channel-metrics { channel: channel })
)

;; Get customer lifetime value
(define-read-only (get-customer-ltv (customer-id (string-ascii 64)))
  (map-get? customer-ltv { customer-id: customer-id })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-journeys: (var-get journey-id-nonce),
    total-campaigns: (var-get campaign-id-nonce),
    total-conversions: (var-get total-conversions),
    total-revenue: (var-get total-revenue),
    avg-order-value: (if (> (var-get total-conversions) u0) 
                       (/ (var-get total-revenue) (var-get total-conversions)) 
                       u0)
  }
)

;; Get attribution weight for model and position
(define-read-only (get-attribution-weight (model (string-ascii 32)) (position uint))
  (map-get? attribution-weights { model: model, position: position })
)


;; title: attribution-modeling-engine
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

