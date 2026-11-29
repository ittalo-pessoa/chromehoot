class GameState
  def self.call(game, participant: nil, teacher: false)
    game.with_lock do
      round = game.current_round
      round&.lock!
      GameSessions::Transition.expire!(round)
      if participant&.reload&.removed_at?
        return { status: "removed", server_time: Time.current.iso8601(3) }
      end
      active = game.participants.where(removed_at: nil).order(:created_at).to_a
      data = {
        status: game.status,
        server_time: Time.current.iso8601(3),
        participants: active.map(&:nickname),
        participant_avatars: active.to_h { |player| [player.nickname, player.avatar_emoji] }
      }
      if teacher
        data[:roster] = active.map { |player| { id: player.id, nickname: player.nickname, avatar: player.avatar_emoji } }
      end
      if round
        data[:round] = { id: round.id, status: round.status, number: game.session_questions.where("position <= ?", round.session_question.position).count, total: game.session_questions.count, closes_at: round.closes_at&.iso8601(3) }
        unless round.status == "pending"
          question = round.session_question
          data[:question] = { statement: question.statement, choices: question.session_choices.map { |c| { id: c.id, text: c.text, letter: ("A".ord + c.position - 1).chr } } }
          data[:question][:image_url] = Rails.application.routes.url_helpers.rails_blob_path(question.image, only_path: true) if question.image.attached?
        end
        answer = participant && round.answers.find_by(participant: participant)
        data[:answered] = answer.present? if participant
        data[:selected_choice_id] = answer.session_choice_id if answer
        if teacher
          data[:answer_count] = round.answers.count
          data[:active_answer_count] = round.answers.where(participant_id: active.map(&:id)).count
        end
        if round.status == "revealed"
          data[:correct_choice_id] = round.session_question.session_choices.find_by!(correct: true).id
          data[:result] = { correct: answer.correct, points: answer.points } if answer
          data[:distribution] = round.answers.group(:session_choice_id).count
        end
      end
      if game.rounds.exists?(status: "revealed") || game.terminal?
        ranking = Rankings::Build.call(game, public_only: true)
        data[:ranking] = ranking.map { |r| r.slice(:rank, :nickname, :points, :correct).merge(avatar: r[:participant].avatar_emoji) }
        ranking.each_with_index { |r, index| data[:ranking][index][:me] = true if r[:participant].id == participant.id } if participant
        if participant && game.status == "finished"
          own = ranking.find { |r| r[:participant].id == participant.id }
          revealed = game.rounds.where(status: "revealed").joins(:session_question).order("session_questions.position")
          answers = participant.answers.where(round_id: revealed.select("rounds.id")).index_by(&:round_id)
          data[:summary] = { nickname: participant.nickname, rank: own[:rank], points: own[:points], correct: own[:correct], total: revealed.size,
            questions: revealed.map { |r| { number: r.session_question.position, correct: answers[r.id]&.correct } } }
        end
      end
      data
    end
  end
end
