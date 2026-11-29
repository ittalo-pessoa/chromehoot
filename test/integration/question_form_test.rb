require "test_helper"

class QuestionFormTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Prof", email: "form@example.test", password: "senha-segura-123")
    @quiz = @user.quizzes.create!(title: "Quiz", subject: "Info")
    post login_path, params: { email: @user.email, password: "senha-segura-123" }
  end

  def attributes(texts, correct: "1")
    { statement: "Pergunta?", time_limit_seconds: 30, correct_choice: correct,
      choices_attributes: texts.each_with_index.to_h { |text, i| [ i.to_s, { text: text } ] } }
  end

  test "radio selection saves exactly one correct choice and can add another" do
    post teacher_quiz_questions_path(@quiz), params: { question: attributes([ "a", "b", "", "", "" ]), add_another: "1" }
    assert_redirected_to new_teacher_quiz_question_path(@quiz)
    question = @quiz.questions.first
    assert_equal [ false, true ], question.choices.map(&:correct?)
    ids = question.choices.map(&:id)
    edited = attributes([ "a", "b" ], correct: "0")
    edited[:choices_attributes].each_value.with_index { |item, i| item[:id] = ids[i] }
    patch teacher_quiz_question_path(@quiz, question), params: { question: edited }
    assert_equal [ true, false ], question.reload.choices.map(&:correct?)
    get edit_teacher_quiz_question_path(@quiz, question)
    assert_select ".choice-row", 5
    assert_select 'input[type=radio][value="0"][checked]', 1
  end

  test "failed validation keeps five rows" do
    post teacher_quiz_questions_path(@quiz), params: { question: attributes([ "a", "", "", "", "" ], correct: "0") }
    assert_response :unprocessable_entity
    assert_select ".choice-row", 5
    assert_select 'input[type=radio][value="0"][checked]', 1
  end

  test "room needs questions" do
    get teacher_quiz_path(@quiz)
    assert_select "form[action='#{teacher_game_sessions_path}'] button[disabled]", 1
  end
end
