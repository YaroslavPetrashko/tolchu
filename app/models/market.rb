require "uri"

class Market < ApplicationRecord
  MIN_OUTCOMES = 2
  MAX_OUTCOMES = 4
  MAX_CLIP_SIZE = 100.megabytes
  CLIP_CONTENT_TYPES = %w[video/mp4 video/webm video/quicktime].freeze
  # Results have to come fast, so no betting window runs longer than ten minutes.
  MAX_BETTING_WINDOW_MINUTES = 10
  BETTING_WINDOW_RANGE = (1..MAX_BETTING_WINDOW_MINUTES).freeze

  belongs_to :creator, class_name: "User", inverse_of: :created_markets
  belongs_to :winning_outcome, class_name: "Outcome", optional: true
  has_many :outcomes, -> { order(:position, :id) }, dependent: :destroy, inverse_of: :market
  has_many :bets, dependent: :restrict_with_error
  has_one_attached :clip
  has_one :sealed_winner, -> { where(sealed_winner: true) }, class_name: "Outcome", inverse_of: :market

  enum :status, { open: "open", locked: "locked", resolved: "resolved", cancelled: "cancelled" },
       default: :open, validate: true

  accepts_nested_attributes_for :outcomes, reject_if: ->(attributes) { attributes["label"].blank? }

  attribute :betting_window_minutes, :integer
  attribute :sealed_answer_label, :string

  validates :question, presence: true, length: { maximum: 140 }
  validates :description, length: { maximum: 500 }
  validates :video_url, presence: true, length: { maximum: 500 }
  validate :video_url_must_be_supported
  validate :uploaded_clip_must_be_supported
  validate :video_url_must_be_unused, if: -> { video_url.present? && (new_record? || will_save_change_to_video_url?) }
  validates :freeze_at, numericality: { greater_than_or_equal_to: 0, less_than: 600 }
  validates :starts_at, numericality: { greater_than_or_equal_to: 0, less_than: 600 }
  validate :clip_start_must_precede_freeze
  validates :locks_at, presence: true
  validates :betting_window_minutes, inclusion: { in: BETTING_WINDOW_RANGE, message: "must be between 1 and #{MAX_BETTING_WINDOW_MINUTES} minutes" },
                                     allow_nil: true
  validate :locks_at_must_be_in_the_future, on: :create
  validate :locks_at_must_be_within_the_longest_window, on: :create
  validate :outcome_count_within_limits
  validate :outcome_labels_must_be_unique
  validate :sealed_answer_must_be_an_outcome, on: :create

  before_validation :apply_betting_window, on: :create
  before_validation :assign_outcome_positions
  before_validation :seal_answer, on: :create
  after_update_commit :broadcast_lifecycle_update, if: -> { saved_change_to_status? || saved_change_to_locks_at? }

  scope :accepting_bets, ->(now = Time.current) { open.where(arel_table[:locks_at].gt(now)) }
  scope :awaiting_result, ->(now = Time.current) { locked.or(open.where(arel_table[:locks_at].lteq(now))) }
  scope :due_for_sealed_settlement, ->(now = Time.current) {
    awaiting_result(now).where(id: Outcome.where(sealed_winner: true).select(:market_id))
  }

  def accepting_bets?(now = Time.current)
    open? && now < locks_at
  end

  def awaiting_result?(now = Time.current)
    locked? || (open? && now >= locks_at)
  end

  def settled?
    resolved? || cancelled?
  end

  # Once betting has closed, a clip can still be played for fun by anyone who has no real bet
  # on it, whether or not the result is in. Practice never touches credits or the pool.
  # The creator declares or already knows the answer, so they see the market as it is.
  def practice_for?(viewer, bet, now = Time.current)
    (resolved? || awaiting_result?(now)) && bet.nil? && viewer&.id != creator_id
  end

  # Records a step in the market's life (locked, resolved, cancelled) without
  # re-running the publishing validations. Those say what a creator may post;
  # a market that predates a rule change must still lock, pay out, and refund.
  # Database constraints still apply.
  def transition!(attributes)
    assign_attributes(attributes)
    save!(validate: false)
  end

  def phase(now = Time.current)
    return status.to_sym if settled?

    accepting_bets?(now) ? :open : :locked
  end

  def contest_score
    Parimutuel.contest_score(outcomes.map(&:pool))
  end

  def projected_multiplier(outcome, stake: 0)
    Parimutuel.projected_multiplier(outcome_pool: outcome.pool, total_pool: total_pool, stake:)
  end

  private
    def clip_start_must_precede_freeze
      return unless starts_at.present? && freeze_at.present? && freeze_at.positive? && starts_at >= freeze_at

      errors.add(:starts_at, "must be before the freeze point")
    end

    def uploaded_clip_must_be_supported
      return unless clip.attached?

      errors.add(:clip, "must be an MP4, WebM or MOV video") unless CLIP_CONTENT_TYPES.include?(clip.blob.content_type)
      errors.add(:clip, "must be 100 MB or smaller") if clip.blob.byte_size > MAX_CLIP_SIZE
    end

    def video_url_must_be_unused
      return if errors[:video_url].any?

      self.class.uncached do
        connection = self.class.connection
        connection.execute("SELECT pg_advisory_xact_lock(hashtextextended(#{connection.quote(video_url)}, 0))")
        if self.class.where(video_url:).where.not(id:).exists?
          errors.add(:video_url, "has already been published. Use a different clip")
        end
      end
    end

    def broadcast_lifecycle_update
      MarketUpdatesChannel.broadcast(id)
    end

    def video_url_must_be_supported
      return if video_url.blank?

      url = video_url.to_s
      unless url.match?(/[\\\s[:cntrl:]]/)
        uri = URI.parse(url)
        return if uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? && supported_clip_host?(uri.host)
        return if url.start_with?("/") && !url.start_with?("//") && uri.host.nil? && uri.path.length > 1
      end

      errors.add(:video_url, "must be an HTTPS link or a root-relative path to a video file")
    rescue URI::InvalidURIError
      errors.add(:video_url, "must be an HTTPS link or a root-relative path to a video file")
    end

    def supported_clip_host?(host)
      return true if host.start_with?("[")

      host != "." && host.length <= 253 && host.delete_suffix(".").split(".", -1).all? do |label|
        label.match?(/\A[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\z/i)
      end
    end

    def apply_betting_window
      self.locks_at = Time.current + betting_window_minutes.minutes if betting_window_minutes.present?
    end

    def assign_outcome_positions
      outcomes.each_with_index { |outcome, index| outcome.position = index }
    end

    def locks_at_must_be_in_the_future
      errors.add(:locks_at, "must be in the future") if locks_at.present? && locks_at <= Time.current
    end

    def locks_at_must_be_within_the_longest_window
      return unless locks_at.present? && locks_at > Time.current + MAX_BETTING_WINDOW_MINUTES.minutes

      errors.add(:locks_at, "can't be more than #{MAX_BETTING_WINDOW_MINUTES} minutes away")
    end

    def outcome_count_within_limits
      count = outcomes.reject(&:marked_for_destruction?).size
      return if count.between?(MIN_OUTCOMES, MAX_OUTCOMES)

      errors.add(:outcomes, "must have between #{MIN_OUTCOMES} and #{MAX_OUTCOMES} options (you have #{count})")
    end

    def seal_answer
      return if sealed_answer_label.nil?

      outcomes.each { |outcome| outcome.sealed_winner = outcome.label.to_s.strip.casecmp?(sealed_answer_label.strip) }
    end

    def sealed_answer_must_be_an_outcome
      return if sealed_answer_label.nil? || outcomes.any?(&:sealed_winner)

      errors.add(:base, "Pick the outcome that actually happens")
    end

    def outcome_labels_must_be_unique
      labels = outcomes.map { |outcome| outcome.label.to_s.strip.downcase }.compact_blank
      errors.add(:outcomes, "must all be different") if labels.uniq.size != labels.size
    end
end
