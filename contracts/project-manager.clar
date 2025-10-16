;; EduBuild Project Manager Contract
;; Manages educational infrastructure projects and their lifecycle

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_PROJECT_NOT_FOUND (err u101))
(define-constant ERR_PROJECT_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_PARAMS (err u103))
(define-constant ERR_PROJECT_EXPIRED (err u104))
(define-constant ERR_PROJECT_NOT_ACTIVE (err u105))
(define-constant ERR_INVALID_MILESTONE (err u106))
(define-constant ERR_ALREADY_COMPLETED (err u107))

;; Project status constants
(define-constant STATUS_PENDING "pending")
(define-constant STATUS_ACTIVE "active")
(define-constant STATUS_FUNDED "funded")
(define-constant STATUS_COMPLETED "completed")
(define-constant STATUS_EXPIRED "expired")
(define-constant STATUS_CANCELLED "cancelled")

;; Data Variables
(define-data-var next-project-id uint u1)
(define-data-var total-projects uint u0)
(define-data-var total-active-projects uint u0)

;; Data Maps
(define-map projects
  { project-id: uint }
  {
    creator: principal,
    title: (string-utf8 100),
    description: (string-utf8 500),
    school-name: (string-utf8 100),
    funding-goal: uint,
    current-funding: uint,
    deadline: uint,
    status: (string-ascii 20),
    created-at: uint,
    milestones-completed: uint,
    total-milestones: uint,
    approved: bool,
    completion-percentage: uint
  }
)

(define-map authorized-schools
  { school-address: principal }
  {
    school-name: (string-utf8 100),
    authorized: bool,
    projects-created: uint
  }
)

(define-map project-milestones
  { project-id: uint, milestone-id: uint }
  {
    description: (string-utf8 200),
    funding-required: uint,
    completed: bool,
    completed-at: (optional uint)
  }
)

;; Authorization Functions
(define-public (authorize-school (school principal) (name (string-utf8 100)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set authorized-schools
      { school-address: school }
      {
        school-name: name,
        authorized: true,
        projects-created: u0
      }
    )
    (ok true)
  )
)

(define-public (revoke-school-authorization (school principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set authorized-schools
      { school-address: school }
      {
        school-name: u"",
        authorized: false,
        projects-created: u0
      }
    )
    (ok true)
  )
)

;; Project Creation and Management
(define-public (create-project 
    (title (string-utf8 100))
    (description (string-utf8 500))
    (school-name (string-utf8 100))
    (funding-goal uint)
    (deadline uint)
    (total-milestones uint)
  )
  (let (
    (project-id (var-get next-project-id))
    (current-block stacks-block-height)
  )
    ;; Validate inputs
    (asserts! (> (len title) u0) ERR_INVALID_PARAMS)
    (asserts! (> funding-goal u0) ERR_INVALID_PARAMS)
    (asserts! (> deadline current-block) ERR_INVALID_PARAMS)
    (asserts! (and (> total-milestones u0) (<= total-milestones u10)) ERR_INVALID_PARAMS)
    
    ;; Check if school is authorized
    (asserts! (default-to false (get authorized (map-get? authorized-schools { school-address: tx-sender }))) ERR_NOT_AUTHORIZED)
    
    ;; Create project
    (map-set projects
      { project-id: project-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        school-name: school-name,
        funding-goal: funding-goal,
        current-funding: u0,
        deadline: deadline,
        status: STATUS_PENDING,
        created-at: current-block,
        milestones-completed: u0,
        total-milestones: total-milestones,
        approved: false,
        completion-percentage: u0
      }
    )
    
    ;; Update counters
    (var-set next-project-id (+ project-id u1))
    (var-set total-projects (+ (var-get total-projects) u1))
    
    ;; Update school project count
    (match (map-get? authorized-schools { school-address: tx-sender })
      school-data (map-set authorized-schools
        { school-address: tx-sender }
        (merge school-data { projects-created: (+ (get projects-created school-data) u1) })
      )
      false
    )
    
    (ok project-id)
  )
)

(define-public (approve-project (project-id uint))
  (let (
    (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status project) STATUS_PENDING) ERR_PROJECT_NOT_ACTIVE)
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        status: STATUS_ACTIVE,
        approved: true
      })
    )
    
    (var-set total-active-projects (+ (var-get total-active-projects) u1))
    (ok true)
  )
)

(define-public (update-project-funding (project-id uint) (new-funding uint))
  (let (
    (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
    (completion-pct (if (> (get funding-goal project) u0)
                      (/ (* new-funding u100) (get funding-goal project))
                      u0))
  )
    ;; Only authorized callers can update funding
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender (get creator project))) ERR_NOT_AUTHORIZED)
    
    (map-set projects
      { project-id: project-id }
      (merge project {
        current-funding: new-funding,
        completion-percentage: (if (<= completion-pct u100) completion-pct u100),
        status: (if (>= new-funding (get funding-goal project)) STATUS_FUNDED (get status project))
      })
    )
    (ok true)
  )
)

(define-public (add-milestone 
    (project-id uint) 
    (milestone-id uint)
    (description (string-utf8 200))
    (funding-required uint)
  )
  (let (
    (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get creator project)) ERR_NOT_AUTHORIZED)
    (asserts! (<= milestone-id (get total-milestones project)) ERR_INVALID_MILESTONE)
    (asserts! (> (len description) u0) ERR_INVALID_PARAMS)
    
    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      {
        description: description,
        funding-required: funding-required,
        completed: false,
        completed-at: none
      }
    )
    (ok true)
  )
)

(define-public (complete-milestone (project-id uint) (milestone-id uint))
  (let (
    (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
    (milestone (unwrap! (map-get? project-milestones { project-id: project-id, milestone-id: milestone-id }) ERR_INVALID_MILESTONE))
  )
    (asserts! (is-eq tx-sender (get creator project)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get completed milestone)) ERR_ALREADY_COMPLETED)
    
    ;; Mark milestone as completed
    (map-set project-milestones
      { project-id: project-id, milestone-id: milestone-id }
      (merge milestone {
        completed: true,
        completed-at: (some stacks-block-height)
      })
    )
    
    ;; Update project milestone count
    (let (
      (new-completed (+ (get milestones-completed project) u1))
    )
      (map-set projects
        { project-id: project-id }
        (merge project {
          milestones-completed: new-completed,
          status: (if (is-eq new-completed (get total-milestones project)) STATUS_COMPLETED (get status project))
        })
      )
      
      ;; If project is completed, decrease active project count
      (if (is-eq new-completed (get total-milestones project))
        (var-set total-active-projects (- (var-get total-active-projects) u1))
        true
      )
    )
    
    (ok true)
  )
)

(define-public (cancel-project (project-id uint))
  (let (
    (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
  )
    (asserts! (or (is-eq tx-sender (get creator project)) (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    (asserts! (not (is-eq (get status project) STATUS_COMPLETED)) ERR_ALREADY_COMPLETED)
    
    (map-set projects
      { project-id: project-id }
      (merge project { status: STATUS_CANCELLED })
    )
    
    (if (is-eq (get status project) STATUS_ACTIVE)
      (var-set total-active-projects (- (var-get total-active-projects) u1))
      true
    )
    
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-project-info (project-id uint))
  (map-get? projects { project-id: project-id })
)

(define-read-only (get-milestone-info (project-id uint) (milestone-id uint))
  (map-get? project-milestones { project-id: project-id, milestone-id: milestone-id })
)

(define-read-only (get-school-info (school principal))
  (map-get? authorized-schools { school-address: school })
)

(define-read-only (is-school-authorized (school principal))
  (default-to false (get authorized (map-get? authorized-schools { school-address: school })))
)

(define-read-only (get-project-count)
  (var-get total-projects)
)

(define-read-only (get-active-project-count)
  (var-get total-active-projects)
)

(define-read-only (get-next-project-id)
  (var-get next-project-id)
)

(define-read-only (is-project-expired (project-id uint))
  (match (map-get? projects { project-id: project-id })
    project (> stacks-block-height (get deadline project))
    false
  )
)

(define-read-only (get-project-progress (project-id uint))
  (match (map-get? projects { project-id: project-id })
    project (some {
      funding-progress: (get completion-percentage project),
      milestones-progress: (if (> (get total-milestones project) u0)
                            (/ (* (get milestones-completed project) u100) (get total-milestones project))
                            u0),
      is-expired: (> stacks-block-height (get deadline project)),
      days-remaining: (if (> (get deadline project) stacks-block-height)
                       (- (get deadline project) stacks-block-height)
                       u0)
    })
    none
  )
)

;; title: project-manager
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

