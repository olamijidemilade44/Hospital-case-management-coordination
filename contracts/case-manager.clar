;; Hospital Case Management Coordination Contract
;; Coordinate patient care, obtain insurance approvals, arrange post-discharge services, manage resources, and optimize care transitions

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-CASE-NOT-FOUND (err u101))
(define-constant ERR-INVALID-STATUS (err u102))
(define-constant ERR-AUTH-NOT-FOUND (err u103))
(define-constant ERR-SERVICE-NOT-FOUND (err u104))
(define-constant ERR-RESOURCE-NOT-AVAILABLE (err u105))
(define-constant ERR-INVALID-PRIORITY (err u106))
(define-constant ERR-ALREADY-EXISTS (err u107))
(define-constant ERR-INVALID-PARAMETERS (err u108))

;; Case status constants
(define-constant STATUS-NEW u1)
(define-constant STATUS-ACTIVE u2)
(define-constant STATUS-AUTH-PENDING u3)
(define-constant STATUS-DISCHARGE-PLANNING u4)
(define-constant STATUS-TRANSITIONING u5)
(define-constant STATUS-CLOSED u6)

;; Authorization status constants
(define-constant AUTH-SUBMITTED u1)
(define-constant AUTH-APPROVED u2)
(define-constant AUTH-DENIED u3)
(define-constant AUTH-APPEALED u4)

;; Priority levels
(define-constant PRIORITY-LOW u1)
(define-constant PRIORITY-MEDIUM u2)
(define-constant PRIORITY-HIGH u3)
(define-constant PRIORITY-URGENT u4)

;; Data Variables
(define-data-var case-id-nonce uint u0)
(define-data-var authorization-id-nonce uint u0)
(define-data-var service-id-nonce uint u0)
(define-data-var resource-id-nonce uint u0)
(define-data-var total-cases uint u0)
(define-data-var total-authorizations uint u0)

;; Data Maps

;; Patient case records
(define-map cases
  { case-id: uint }
  {
    patient-id: (string-ascii 50),
    case-manager: principal,
    status: uint,
    priority: uint,
    diagnosis: (string-ascii 200),
    admission-date: uint,
    complexity-score: uint,
    created-at: uint,
    updated-at: uint,
    discharge-date: (optional uint),
    readmission-risk: uint,
    active: bool
  }
)

;; Insurance authorization tracking
(define-map authorizations
  { auth-id: uint }
  {
    case-id: uint,
    service-type: (string-ascii 100),
    insurance-provider: (string-ascii 100),
    status: uint,
    submitted-date: uint,
    decision-date: (optional uint),
    requested-by: principal,
    approved-amount: (optional uint),
    denial-reason: (optional (string-ascii 200)),
    appeal-submitted: bool
  }
)

;; Post-discharge services
(define-map services
  { service-id: uint }
  {
    case-id: uint,
    service-type: (string-ascii 100),
    provider-name: (string-ascii 100),
    scheduled-date: uint,
    status: (string-ascii 50),
    coordinator: principal,
    completed: bool,
    notes: (string-ascii 300)
  }
)

;; Resource allocation
(define-map resources
  { resource-id: uint }
  {
    resource-type: (string-ascii 50),
    allocated-to: principal,
    case-id: uint,
    allocation-date: uint,
    quantity: uint,
    available: bool
  }
)

;; Care transitions documentation
(define-map transitions
  { case-id: uint, transition-id: uint }
  {
    from-location: (string-ascii 100),
    to-location: (string-ascii 100),
    transition-date: uint,
    documented-by: principal,
    patient-stable: bool,
    follow-up-scheduled: bool,
    medications-reconciled: bool,
    caregiver-educated: bool
  }
)

;; Outcome tracking
(define-map outcomes
  { case-id: uint }
  {
    readmitted-30-days: bool,
    readmission-date: (optional uint),
    complications: bool,
    patient-satisfaction: uint,
    care-goals-met: bool,
    total-cost: uint,
    length-of-stay: uint
  }
)

;; Case manager assignments
(define-map case-manager-workload
  { manager: principal }
  { active-cases: uint, max-capacity: uint }
)

;; Authorization helpers
(define-map case-authorizations
  { case-id: uint }
  { auth-ids: (list 20 uint) }
)

;; Service helpers
(define-map case-services
  { case-id: uint }
  { service-ids: (list 30 uint) }
)

;; Read-only functions

(define-read-only (get-case (case-id uint))
  (map-get? cases { case-id: case-id })
)

(define-read-only (get-authorization (auth-id uint))
  (map-get? authorizations { auth-id: auth-id })
)

(define-read-only (get-service (service-id uint))
  (map-get? services { service-id: service-id })
)

(define-read-only (get-resource (resource-id uint))
  (map-get? resources { resource-id: resource-id })
)

(define-read-only (get-case-outcome (case-id uint))
  (map-get? outcomes { case-id: case-id })
)

(define-read-only (get-manager-workload (manager principal))
  (default-to 
    { active-cases: u0, max-capacity: u20 }
    (map-get? case-manager-workload { manager: manager })
  )
)

(define-read-only (get-total-cases)
  (var-get total-cases)
)

(define-read-only (get-total-authorizations)
  (var-get total-authorizations)
)

(define-read-only (get-case-authorizations (case-id uint))
  (default-to 
    { auth-ids: (list) }
    (map-get? case-authorizations { case-id: case-id })
  )
)

(define-read-only (get-case-services (case-id uint))
  (default-to 
    { service-ids: (list) }
    (map-get? case-services { case-id: case-id })
  )
)

;; Public functions

;; Register new patient case
(define-public (register-case 
  (patient-id (string-ascii 50))
  (diagnosis (string-ascii 200))
  (priority uint)
  (complexity-score uint)
  (readmission-risk uint))
  (let
    (
      (new-case-id (+ (var-get case-id-nonce) u1))
      (current-workload (get active-cases (get-manager-workload tx-sender)))
      (max-capacity (get max-capacity (get-manager-workload tx-sender)))
    )
    (asserts! (and (>= priority PRIORITY-LOW) (<= priority PRIORITY-URGENT)) ERR-INVALID-PRIORITY)
    (asserts! (<= complexity-score u10) ERR-INVALID-PARAMETERS)
    (asserts! (<= readmission-risk u100) ERR-INVALID-PARAMETERS)
    (asserts! (< current-workload max-capacity) ERR-RESOURCE-NOT-AVAILABLE)
    
    (map-set cases
      { case-id: new-case-id }
      {
        patient-id: patient-id,
        case-manager: tx-sender,
        status: STATUS-NEW,
        priority: priority,
        diagnosis: diagnosis,
        admission-date: block-height,
        complexity-score: complexity-score,
        created-at: block-height,
        updated-at: block-height,
        discharge-date: none,
        readmission-risk: readmission-risk,
        active: true
      }
    )
    
    (map-set case-manager-workload
      { manager: tx-sender }
      { active-cases: (+ current-workload u1), max-capacity: max-capacity }
    )
    
    (var-set case-id-nonce new-case-id)
    (var-set total-cases (+ (var-get total-cases) u1))
    (ok new-case-id)
  )
)

;; Update case status
(define-public (update-case-status (case-id uint) (new-status uint))
  (let
    (
      (case-data (unwrap! (get-case case-id) ERR-CASE-NOT-FOUND))
    )
    (asserts! (is-eq (get case-manager case-data) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= new-status STATUS-NEW) (<= new-status STATUS-CLOSED)) ERR-INVALID-STATUS)
    
    (map-set cases
      { case-id: case-id }
      (merge case-data { status: new-status, updated-at: block-height })
    )
    (ok true)
  )
)

;; Submit insurance authorization request
(define-public (submit-authorization
  (case-id uint)
  (service-type (string-ascii 100))
  (insurance-provider (string-ascii 100)))
  (let
    (
      (case-data (unwrap! (get-case case-id) ERR-CASE-NOT-FOUND))
      (new-auth-id (+ (var-get authorization-id-nonce) u1))
      (current-auths (get auth-ids (get-case-authorizations case-id)))
    )
    (asserts! (is-eq (get case-manager case-data) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get active case-data) ERR-INVALID-STATUS)
    
    (map-set authorizations
      { auth-id: new-auth-id }
      {
        case-id: case-id,
        service-type: service-type,
        insurance-provider: insurance-provider,
        status: AUTH-SUBMITTED,
        submitted-date: block-height,
        decision-date: none,
        requested-by: tx-sender,
        approved-amount: none,
        denial-reason: none,
        appeal-submitted: false
      }
    )
    
    (map-set case-authorizations
      { case-id: case-id }
      { auth-ids: (unwrap! (as-max-len? (append current-auths new-auth-id) u20) ERR-INVALID-PARAMETERS) }
    )
    
    (var-set authorization-id-nonce new-auth-id)
    (var-set total-authorizations (+ (var-get total-authorizations) u1))
    (ok new-auth-id)
  )
)

;; Approve or deny authorization
(define-public (process-authorization
  (auth-id uint)
  (approved bool)
  (amount (optional uint))
  (denial-reason (optional (string-ascii 200))))
  (let
    (
      (auth-data (unwrap! (get-authorization auth-id) ERR-AUTH-NOT-FOUND))
    )
    (map-set authorizations
      { auth-id: auth-id }
      (merge auth-data {
        status: (if approved AUTH-APPROVED AUTH-DENIED),
        decision-date: (some block-height),
        approved-amount: amount,
        denial-reason: denial-reason
      })
    )
    (ok true)
  )
)

;; Schedule post-discharge service
(define-public (schedule-service
  (case-id uint)
  (service-type (string-ascii 100))
  (provider-name (string-ascii 100))
  (scheduled-date uint)
  (notes (string-ascii 300)))
  (let
    (
      (case-data (unwrap! (get-case case-id) ERR-CASE-NOT-FOUND))
      (new-service-id (+ (var-get service-id-nonce) u1))
      (current-services (get service-ids (get-case-services case-id)))
    )
    (asserts! (is-eq (get case-manager case-data) tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set services
      { service-id: new-service-id }
      {
        case-id: case-id,
        service-type: service-type,
        provider-name: provider-name,
        scheduled-date: scheduled-date,
        status: "scheduled",
        coordinator: tx-sender,
        completed: false,
        notes: notes
      }
    )
    
    (map-set case-services
      { case-id: case-id }
      { service-ids: (unwrap! (as-max-len? (append current-services new-service-id) u30) ERR-INVALID-PARAMETERS) }
    )
    
    (var-set service-id-nonce new-service-id)
    (ok new-service-id)
  )
)

;; Allocate resource to case
(define-public (allocate-resource
  (case-id uint)
  (resource-type (string-ascii 50))
  (quantity uint))
  (let
    (
      (case-data (unwrap! (get-case case-id) ERR-CASE-NOT-FOUND))
      (new-resource-id (+ (var-get resource-id-nonce) u1))
    )
    (asserts! (is-eq (get case-manager case-data) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> quantity u0) ERR-INVALID-PARAMETERS)
    
    (map-set resources
      { resource-id: new-resource-id }
      {
        resource-type: resource-type,
        allocated-to: tx-sender,
        case-id: case-id,
        allocation-date: block-height,
        quantity: quantity,
        available: true
      }
    )
    
    (var-set resource-id-nonce new-resource-id)
    (ok new-resource-id)
  )
)

;; Document care transition
(define-public (document-transition
  (case-id uint)
  (transition-id uint)
  (from-location (string-ascii 100))
  (to-location (string-ascii 100))
  (patient-stable bool)
  (follow-up-scheduled bool)
  (medications-reconciled bool)
  (caregiver-educated bool))
  (let
    (
      (case-data (unwrap! (get-case case-id) ERR-CASE-NOT-FOUND))
    )
    (asserts! (is-eq (get case-manager case-data) tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set transitions
      { case-id: case-id, transition-id: transition-id }
      {
        from-location: from-location,
        to-location: to-location,
        transition-date: block-height,
        documented-by: tx-sender,
        patient-stable: patient-stable,
        follow-up-scheduled: follow-up-scheduled,
        medications-reconciled: medications-reconciled,
        caregiver-educated: caregiver-educated
      }
    )
    (ok true)
  )
)

;; Track case outcome
(define-public (track-outcome
  (case-id uint)
  (readmitted bool)
  (readmission-date (optional uint))
  (complications bool)
  (satisfaction uint)
  (goals-met bool)
  (total-cost uint)
  (length-of-stay uint))
  (let
    (
      (case-data (unwrap! (get-case case-id) ERR-CASE-NOT-FOUND))
    )
    (asserts! (is-eq (get case-manager case-data) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (<= satisfaction u10) ERR-INVALID-PARAMETERS)
    
    (map-set outcomes
      { case-id: case-id }
      {
        readmitted-30-days: readmitted,
        readmission-date: readmission-date,
        complications: complications,
        patient-satisfaction: satisfaction,
        care-goals-met: goals-met,
        total-cost: total-cost,
        length-of-stay: length-of-stay
      }
    )
    (ok true)
  )
)

;; Close case
(define-public (close-case (case-id uint))
  (let
    (
      (case-data (unwrap! (get-case case-id) ERR-CASE-NOT-FOUND))
      (current-workload (get active-cases (get-manager-workload tx-sender)))
      (max-capacity (get max-capacity (get-manager-workload tx-sender)))
    )
    (asserts! (is-eq (get case-manager case-data) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get active case-data) ERR-INVALID-STATUS)
    
    (map-set cases
      { case-id: case-id }
      (merge case-data {
        status: STATUS-CLOSED,
        active: false,
        discharge-date: (some block-height),
        updated-at: block-height
      })
    )
    
    (map-set case-manager-workload
      { manager: tx-sender }
      { active-cases: (- current-workload u1), max-capacity: max-capacity }
    )
    
    (ok true)
  )
)

;; Update service status
(define-public (update-service-status
  (service-id uint)
  (new-status (string-ascii 50))
  (completed bool))
  (let
    (
      (service-data (unwrap! (get-service service-id) ERR-SERVICE-NOT-FOUND))
    )
    (asserts! (is-eq (get coordinator service-data) tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set services
      { service-id: service-id }
      (merge service-data {
        status: new-status,
        completed: completed
      })
    )
    (ok true)
  )
)

;; Set case manager capacity
(define-public (set-manager-capacity (max-capacity uint))
  (let
    (
      (current-workload (get active-cases (get-manager-workload tx-sender)))
    )
    (asserts! (>= max-capacity current-workload) ERR-INVALID-PARAMETERS)
    
    (map-set case-manager-workload
      { manager: tx-sender }
      { active-cases: current-workload, max-capacity: max-capacity }
    )
    (ok true)
  )
)


;; title: case-manager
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

