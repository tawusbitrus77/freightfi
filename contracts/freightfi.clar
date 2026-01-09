;; FreightFi - Blockchain Freight Payment Automation
;; A smart settlement layer for automated freight payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-amount (err u106))
(define-constant err-dispute-window-closed (err u107))
(define-constant err-already-disputed (err u108))
(define-constant err-not-disputed (err u109))
(define-constant err-contract-paused (err u110))
(define-constant err-invalid-percentage (err u111))

;; Shipment status codes
(define-constant status-created u0)
(define-constant status-pickup-confirmed u1)
(define-constant status-in-transit u2)
(define-constant status-delivered u3)
(define-constant status-cancelled u4)
(define-constant status-disputed u5)
(define-constant status-resolved u6)

;; Platform fee (2% = 200 basis points)
(define-constant platform-fee-bps u200)
(define-constant basis-points u10000)

;; Dispute window (in blocks, approximately 72 hours)
(define-constant dispute-window-blocks u432)

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var shipment-nonce uint u0)
(define-data-var total-volume uint u0)
(define-data-var platform-fees-collected uint u0)

;; Data Maps
(define-map shipments
  { shipment-id: uint }
  {
    shipper: principal,
    carrier: principal,
    broker: (optional principal),
    total-amount: uint,
    broker-fee-percentage: uint,
    pickup-location: (string-ascii 100),
    delivery-location: (string-ascii 100),
    status: uint,
    created-at: uint,
    pickup-confirmed-at: uint,
    delivered-at: uint,
    dispute-initiated-at: uint,
    pickup-payment-percentage: uint,
    is-disputed: bool
  }
)

(define-map shipment-payments
  { shipment-id: uint }
  {
    escrow-amount: uint,
    pickup-amount-paid: uint,
    delivery-amount-paid: uint,
    broker-fee-paid: uint,
    platform-fee-paid: uint,
    total-paid: uint
  }
)

(define-map user-stats
  { user: principal }
  {
    total-shipments: uint,
    completed-shipments: uint,
    total-volume: uint,
    disputes-initiated: uint,
    disputes-resolved: uint
  }
)

;; Private Functions

(define-private (calculate-fee (amount uint) (bps uint))
  (/ (* amount bps) basis-points)
)

(define-private (get-next-shipment-id)
  (let ((current-nonce (var-get shipment-nonce)))
    (var-set shipment-nonce (+ current-nonce u1))
    current-nonce
  )
)

(define-private (update-user-stats (user principal) (shipment-count uint) (completed uint) (volume uint) (dispute-count uint))
  (let (
    (current-stats (default-to 
      { total-shipments: u0, completed-shipments: u0, total-volume: u0, disputes-initiated: u0, disputes-resolved: u0 }
      (map-get? user-stats { user: user })
    ))
  )
    (map-set user-stats
      { user: user }
      {
        total-shipments: (+ (get total-shipments current-stats) shipment-count),
        completed-shipments: (+ (get completed-shipments current-stats) completed),
        total-volume: (+ (get total-volume current-stats) volume),
        disputes-initiated: (+ (get disputes-initiated current-stats) dispute-count),
        disputes-resolved: (get disputes-resolved current-stats)
      }
    )
  )
)

(define-private (calculate-pickup-amount (total-amount uint) (pickup-percentage uint))
  (/ (* total-amount pickup-percentage) u100)
)

(define-private (is-within-dispute-window (delivered-at uint))
  (< (- stacks-block-height delivered-at) dispute-window-blocks)
)

;; Public Functions

(define-public (create-shipment
  (carrier principal)
  (broker (optional principal))
  (total-amount uint)
  (broker-fee-percentage uint)
  (pickup-location (string-ascii 100))
  (delivery-location (string-ascii 100))
  (pickup-payment-percentage uint)
)
  (let (
    (shipment-id (get-next-shipment-id))
    (platform-fee (calculate-fee total-amount platform-fee-bps))
    (escrow-amount (+ total-amount platform-fee))
  )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (> total-amount u0) err-invalid-amount)
    (asserts! (<= broker-fee-percentage u20) err-invalid-percentage)
    (asserts! (<= pickup-payment-percentage u50) err-invalid-percentage)
    
    ;; Transfer funds to contract for escrow
    (try! (stx-transfer? escrow-amount tx-sender (as-contract tx-sender)))
    
    ;; Create shipment record
    (map-set shipments
      { shipment-id: shipment-id }
      {
        shipper: tx-sender,
        carrier: carrier,
        broker: broker,
        total-amount: total-amount,
        broker-fee-percentage: broker-fee-percentage,
        pickup-location: pickup-location,
        delivery-location: delivery-location,
        status: status-created,
        created-at: stacks-block-height,
        pickup-confirmed-at: u0,
        delivered-at: u0,
        dispute-initiated-at: u0,
        pickup-payment-percentage: pickup-payment-percentage,
        is-disputed: false
      }
    )
    
    ;; Initialize payment tracking
    (map-set shipment-payments
      { shipment-id: shipment-id }
      {
        escrow-amount: escrow-amount,
        pickup-amount-paid: u0,
        delivery-amount-paid: u0,
        broker-fee-paid: u0,
        platform-fee-paid: u0,
        total-paid: u0
      }
    )
    
    ;; Update stats
    (update-user-stats tx-sender u1 u0 total-amount u0)
    (var-set total-volume (+ (var-get total-volume) total-amount))
    
    (ok shipment-id)
  )
)

(define-public (confirm-pickup (shipment-id uint))
  (let (
    (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id }) err-not-found))
    (payment-info (unwrap! (map-get? shipment-payments { shipment-id: shipment-id }) err-not-found))
  )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-eq tx-sender (get carrier shipment)) err-unauthorized)
    (asserts! (is-eq (get status shipment) status-created) err-invalid-status)
    
    ;; Update shipment status
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { 
        status: status-pickup-confirmed,
        pickup-confirmed-at: stacks-block-height
      })
    )
    
    ;; Process pickup payment if percentage is set
    (if (> (get pickup-payment-percentage shipment) u0)
      (let (
        (pickup-amount (calculate-pickup-amount (get total-amount shipment) (get pickup-payment-percentage shipment)))
      )
        (try! (as-contract (stx-transfer? pickup-amount tx-sender (get carrier shipment))))
        (map-set shipment-payments
          { shipment-id: shipment-id }
          (merge payment-info {
            pickup-amount-paid: pickup-amount,
            total-paid: pickup-amount
          })
        )
        (ok true)
      )
      (ok true)
    )
  )
)

(define-public (update-to-in-transit (shipment-id uint))
  (let (
    (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id }) err-not-found))
  )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-eq tx-sender (get carrier shipment)) err-unauthorized)
    (asserts! (is-eq (get status shipment) status-pickup-confirmed) err-invalid-status)
    
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { status: status-in-transit })
    )
    
    (ok true)
  )
)

(define-public (confirm-delivery (shipment-id uint))
  (let (
    (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id }) err-not-found))
  )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-eq tx-sender (get carrier shipment)) err-unauthorized)
    (asserts! (is-eq (get status shipment) status-in-transit) err-invalid-status)
    
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { 
        status: status-delivered,
        delivered-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (release-payment (shipment-id uint))
  (let (
    (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id }) err-not-found))
    (payment-info (unwrap! (map-get? shipment-payments { shipment-id: shipment-id }) err-not-found))
    (platform-fee (calculate-fee (get total-amount shipment) platform-fee-bps))
    (broker-fee (if (is-some (get broker shipment))
      (calculate-fee (get total-amount shipment) (* (get broker-fee-percentage shipment) u100))
      u0
    ))
    (pickup-paid (get pickup-amount-paid payment-info))
    (remaining-amount (- (get total-amount shipment) pickup-paid))
    (carrier-payment (- remaining-amount broker-fee))
  )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-eq (get status shipment) status-delivered) err-invalid-status)
    (asserts! (not (get is-disputed shipment)) err-already-disputed)
    (asserts! (or 
      (is-eq tx-sender (get shipper shipment))
      (is-eq tx-sender (get carrier shipment))
    ) err-unauthorized)
    
    ;; Pay carrier
    (try! (as-contract (stx-transfer? carrier-payment tx-sender (get carrier shipment))))
    
    ;; Pay broker if exists
    (if (is-some (get broker shipment))
      (try! (as-contract (stx-transfer? broker-fee tx-sender (unwrap-panic (get broker shipment)))))
      true
    )
    
    ;; Collect platform fee
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    (var-set platform-fees-collected (+ (var-get platform-fees-collected) platform-fee))
    
    ;; Update payment record
    (map-set shipment-payments
      { shipment-id: shipment-id }
      (merge payment-info {
        delivery-amount-paid: carrier-payment,
        broker-fee-paid: broker-fee,
        platform-fee-paid: platform-fee,
        total-paid: (+ pickup-paid carrier-payment broker-fee platform-fee)
      })
    )
    
    ;; Update shipment to resolved
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { status: status-resolved })
    )
    
    ;; Update user stats
    (update-user-stats (get shipper shipment) u0 u1 u0 u0)
    (update-user-stats (get carrier shipment) u0 u1 u0 u0)
    
    (ok true)
  )
)

(define-public (initiate-dispute (shipment-id uint) (reason (string-ascii 200)))
  (let (
    (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id }) err-not-found))
  )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (not (get is-disputed shipment)) err-already-disputed)
    (asserts! (is-eq (get status shipment) status-delivered) err-invalid-status)
    (asserts! (is-within-dispute-window (get delivered-at shipment)) err-dispute-window-closed)
    (asserts! (or 
      (is-eq tx-sender (get shipper shipment))
      (is-eq tx-sender (get carrier shipment))
    ) err-unauthorized)
    
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment {
        status: status-disputed,
        is-disputed: true,
        dispute-initiated-at: stacks-block-height
      })
    )
    
    (update-user-stats tx-sender u0 u0 u0 u1)
    
    (ok true)
  )
)

(define-public (resolve-dispute (shipment-id uint) (shipper-refund-percentage uint))
  (let (
    (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id }) err-not-found))
    (payment-info (unwrap! (map-get? shipment-payments { shipment-id: shipment-id }) err-not-found))
    (escrow-remaining (- (get escrow-amount payment-info) (get total-paid payment-info)))
    (shipper-refund (/ (* escrow-remaining shipper-refund-percentage) u100))
    (carrier-payment (- escrow-remaining shipper-refund))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get is-disputed shipment) err-not-disputed)
    (asserts! (<= shipper-refund-percentage u100) err-invalid-percentage)
    
    ;; Refund shipper
    (if (> shipper-refund u0)
      (try! (as-contract (stx-transfer? shipper-refund tx-sender (get shipper shipment))))
      true
    )
    
    ;; Pay carrier
    (if (> carrier-payment u0)
      (try! (as-contract (stx-transfer? carrier-payment tx-sender (get carrier shipment))))
      true
    )
    
    ;; Update shipment
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { status: status-resolved })
    )
    
    (ok true)
  )
)

(define-public (cancel-shipment (shipment-id uint))
  (let (
    (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id }) err-not-found))
    (payment-info (unwrap! (map-get? shipment-payments { shipment-id: shipment-id }) err-not-found))
  )
    (asserts! (not (var-get contract-paused)) err-contract-paused)
    (asserts! (is-eq tx-sender (get shipper shipment)) err-unauthorized)
    (asserts! (is-eq (get status shipment) status-created) err-invalid-status)
    
    ;; Refund shipper
    (try! (as-contract (stx-transfer? (get escrow-amount payment-info) tx-sender (get shipper shipment))))
    
    ;; Update shipment status
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { status: status-cancelled })
    )
    
    (ok true)
  )
)

(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; Read-Only Functions

(define-read-only (get-shipment (shipment-id uint))
  (map-get? shipments { shipment-id: shipment-id })
)

(define-read-only (get-shipment-payment (shipment-id uint))
  (map-get? shipment-payments { shipment-id: shipment-id })
)

(define-read-only (get-user-stats (user principal))
  (map-get? user-stats { user: user })
)

(define-read-only (get-shipment-status (shipment-id uint))
  (match (map-get? shipments { shipment-id: shipment-id })
    shipment (ok (get status shipment))
    err-not-found
  )
)

(define-read-only (calculate-broker-fee (total-amount uint) (broker-fee-percentage uint))
  (ok (calculate-fee total-amount (* broker-fee-percentage u100)))
)

(define-read-only (calculate-platform-fee (total-amount uint))
  (ok (calculate-fee total-amount platform-fee-bps))
)

(define-read-only (is-dispute-window-open (shipment-id uint))
  (match (map-get? shipments { shipment-id: shipment-id })
    shipment
      (if (is-eq (get status shipment) status-delivered)
        (ok (is-within-dispute-window (get delivered-at shipment)))
        (ok false)
      )
    err-not-found
  )
)

(define-read-only (get-total-platform-volume)
  (ok (var-get total-volume))
)

(define-read-only (get-platform-fees-collected)
  (ok (var-get platform-fees-collected))
)

(define-read-only (is-contract-paused)
  (ok (var-get contract-paused))
)

(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; title: freightfi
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

