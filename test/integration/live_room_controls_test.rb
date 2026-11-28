require "test_helper"

class LiveRoomControlsTest < ActionDispatch::IntegrationTest
  test "chosen avatar survives recovery and the teacher can remove a student during a question" do
    quiz = make_quiz(count: 1)
    game = GameSessions::Create.call(quiz)
    teacher = open_session
    teacher.post login_path, params: { email: quiz.user.email, password: "uma-senha-local-segura" }
    teacher.get teacher_game_session_path(game)
    assert Nokogiri::HTML(teacher.response.body).at_css('template [name="participant_id"]')
    teacher.get projector_teacher_game_session_path(game)
    assert_equal game.join_code, Nokogiri::HTML(teacher.response.body).at_css(".projection-pin strong").text
    refute Nokogiri::HTML(teacher.response.body).at_css('[data-game-target="roster"]')

    student = open_session
    student.post join_path, params: { code: game.join_code, nickname: "Lia", avatar: "panda" }
    student.post join_path, params: { code: game.join_code, nickname: "Lia", avatar: "robot" }
    student.follow_redirect!
    assert_equal "🐼", Nokogiri::HTML(student.response.body).at_css(".player-avatar").text
    player = game.participants.find_by!(nickname: "Lia")

    teacher.get state_teacher_game_session_path(game), as: :json
    assert_equal [{ "id" => player.id, "nickname" => "Lia", "avatar" => "🐼" }], teacher.response.parsed_body["roster"]
    student.get play_state_path, as: :json
    assert_equal({ "Lia" => "🐼" }, student.response.parsed_body["participant_avatars"])
    refute student.response.parsed_body.key?("roster")

    teacher.post command_teacher_game_session_path(game), params: { command: "start" }, as: :json
    assert_equal 204, teacher.response.status
    round = game.reload.current_round
    teacher.post command_teacher_game_session_path(game), params: { command: "open_question", round_id: round.id }, as: :json
    assert_equal "open", round.reload.status

    teacher.post remove_participant_teacher_game_session_path(game),
      params: { _method: "patch", participant_id: player.id }, headers: { "Accept" => "application/json" }
    assert_equal 204, teacher.response.status
    student.get play_state_path, as: :json
    assert_equal "removed", student.response.parsed_body["status"]
    student.post play_answer_path, params: { round_id: round.id, choice_id: round.session_question.session_choices.first.id }, as: :json
    assert_equal 422, student.response.status
    teacher.get state_teacher_game_session_path(game), as: :json
    assert_empty teacher.response.parsed_body["roster"]
  end
end
