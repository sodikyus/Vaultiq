;; Vaultiq Smart Contract
;; Secure your STX in digital vaults and receive VaultGuard certificates
;; Withdraw your assets when the vault timer expires

;; Constants
(define-constant ADMIN tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_NOT_ENOUGH_FUNDS (err u201))
(define-constant ERR_VAULT_NOT_EXISTS (err u202))
(define-constant ERR_VAULT_SEALED (err u203))
(define-constant ERR_ZERO_AMOUNT (err u204))
(define-constant ERR_SHORT_DURATION (err u205))
(define-constant ERR_VAULT_OPENED (err u206))

;; Minimum vault duration in blocks (approximately 1 day = 144 blocks)
(define-constant MIN_VAULT_DURATION u144)

;; Certificate token implementation
(define-fungible-token vault-certificate)

;; Storage Variables
(define-data-var certificate-title (string-ascii 32) "VaultGuard Certificate")
(define-data-var certificate-code (string-ascii 10) "VGC")
(define-data-var decimal-precision uint u6)
(define-data-var certificates-issued uint u0)
(define-data-var vault-sequence uint u0)

;; Storage Maps
(define-map secure-vaults
  { owner: principal, vault-num: uint }
  {
    secured-amount: uint,
    sealed-at: uint,
    opens-at: uint,
    is-opened: bool
  }
)

(define-map owner-vaults
  { owner: principal }
  { vault-numbers: (list 100 uint) }
)

;; Query functions
(define-read-only (get-certificate-title)
  (ok (var-get certificate-title))
)

(define-read-only (get-certificate-code)
  (ok (var-get certificate-code))
)

(define-read-only (get-decimal-precision)
  (ok (var-get decimal-precision))
)

(define-read-only (get-certificates-issued)
  (ok (ft-get-supply vault-certificate))
)

(define-read-only (get-certificate-balance (holder principal))
  (ok (ft-get-balance vault-certificate holder))
)

(define-read-only (get-vault-details (owner principal) (vault-num uint))
  (map-get? secure-vaults { owner: owner, vault-num: vault-num })
)

(define-read-only (get-owner-vaults (owner principal))
  (default-to 
    { vault-numbers: (list) }
    (map-get? owner-vaults { owner: owner })
  )
)

(define-read-only (get-current-height)
  (ok stacks-block-height)
)

(define-read-only (is-vault-ready (owner principal) (vault-num uint))
  (match (map-get? secure-vaults { owner: owner, vault-num: vault-num })
    vault-info
    (and 
      (>= stacks-block-height (get opens-at vault-info))
      (not (get is-opened vault-info))
    )
    false
  )
)

(define-read-only (get-vault-sequence)
  (var-get vault-sequence)
)

;; Helper functions
(define-private (register-vault-number (owner principal) (vault-num uint))
  (let ((existing-nums (get vault-numbers (get-owner-vaults owner))))
    (match (as-max-len? (append existing-nums vault-num) u100)
      updated-list (map-set owner-vaults
                     { owner: owner }
                     { vault-numbers: updated-list })
      (map-set owner-vaults
        { owner: owner }
        { vault-numbers: existing-nums })
    )
  )
)

;; Core functions
(define-public (send-certificates (quantity uint) (sender principal) (recipient principal) (note (optional (buff 34))))
  (begin
    (asserts! (or (is-eq sender tx-sender) (is-eq sender ADMIN)) ERR_NOT_AUTHORIZED)
    (ft-transfer? vault-certificate quantity sender recipient)
  )
)

(define-public (secure-and-certify (deposit-amount uint) (vault-duration uint))
  (let (
    (vault-num (+ (var-get vault-sequence) u1))
    (opens-at (+ stacks-block-height vault-duration))
    (owner tx-sender)
  )
    ;; Validation checks
    (asserts! (> deposit-amount u0) ERR_ZERO_AMOUNT)
    (asserts! (>= vault-duration MIN_VAULT_DURATION) ERR_SHORT_DURATION)
    (asserts! (>= (stx-get-balance owner) deposit-amount) ERR_NOT_ENOUGH_FUNDS)
    
    ;; Deposit STX to vault
    (try! (stx-transfer? deposit-amount owner (as-contract tx-sender)))
    
    ;; Issue certificates to owner
    (try! (ft-mint? vault-certificate deposit-amount owner))
    
    ;; Create vault record
    (map-set secure-vaults
      { owner: owner, vault-num: vault-num }
      {
        secured-amount: deposit-amount,
        sealed-at: stacks-block-height,
        opens-at: opens-at,
        is-opened: false
      }
    )
    
    ;; Register vault number
    (register-vault-number owner vault-num)
    
    ;; Increment sequence
    (var-set vault-sequence vault-num)
    
    (ok { vault-num: vault-num, opens-at: opens-at })
  )
)

(define-public (withdraw-and-redeem (vault-num uint))
  (let (
    (owner tx-sender)
    (vault-key { owner: owner, vault-num: vault-num })
  )
    (match (map-get? secure-vaults vault-key)
      vault-info
      (begin
        ;; Check withdrawal conditions
        (asserts! (not (get is-opened vault-info)) ERR_VAULT_OPENED)
        (asserts! (>= stacks-block-height (get opens-at vault-info)) ERR_VAULT_SEALED)
        (asserts! (>= (ft-get-balance vault-certificate owner) (get secured-amount vault-info)) ERR_NOT_ENOUGH_FUNDS)
        
        ;; Redeem certificates
        (try! (ft-burn? vault-certificate (get secured-amount vault-info) owner))
        
        ;; Return STX to owner
        (try! (as-contract (stx-transfer? (get secured-amount vault-info) tx-sender owner)))
        
        ;; Update vault status
        (map-set secure-vaults
          vault-key
          (merge vault-info { is-opened: true })
        )
        
        (ok (get secured-amount vault-info))
      )
      ERR_VAULT_NOT_EXISTS
    )
  )
)

(define-public (admin-release (owner principal) (vault-num uint))
  (let (
    (vault-key { owner: owner, vault-num: vault-num })
  )
    ;; Admin access only
    (asserts! (is-eq tx-sender ADMIN) ERR_NOT_AUTHORIZED)
    
    (match (map-get? secure-vaults vault-key)
      vault-info
      (begin
        ;; Validate release conditions
        (asserts! (not (get is-opened vault-info)) ERR_VAULT_OPENED)
        (asserts! (>= (ft-get-balance vault-certificate owner) (get secured-amount vault-info)) ERR_NOT_ENOUGH_FUNDS)
        
        ;; Burn certificates
        (try! (ft-burn? vault-certificate (get secured-amount vault-info) owner))
        
        ;; Release STX to owner
        (try! (as-contract (stx-transfer? (get secured-amount vault-info) tx-sender owner)))
        
        ;; Mark as opened
        (map-set secure-vaults
          vault-key
          (merge vault-info { is-opened: true })
        )
        
        (ok (get secured-amount vault-info))
      )
      ERR_VAULT_NOT_EXISTS
    )
  )
)

;; Contract initialization
(print "VaultGuard contract deployed and ready")