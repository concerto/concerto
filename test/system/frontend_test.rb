require "application_system_test_case"

class FrontendTest < ApplicationSystemTestCase
  setup do
    @screen = screens(:e2e)
  end

  test "frontend runs" do
    visit frontend_player_url(@screen)

    text_content = [ rich_texts(:e2e_ticker_1), rich_texts(:e2e_ticker_2) ]
    graphic_content = [ graphics(:e2e_graphic_1), graphics(:e2e_graphic_2) ]

    loop_count = 0

    while loop_count < 30 && (text_content.length > 0 || graphic_content.length > 0)
      text_content.delete_if do |item|
        page.has_text?(item.text)
      end

      graphic_content.delete_if do |item|
        page.html.include? rails_blob_path(item.image, only_path: true)
      end

      sleep 0.5

      loop_count += 1
    end

    assert text_content.empty?, "#{text_content.length} pieces of text content not shown:\n #{text_content.to_yaml}"
    assert graphic_content.empty?, "#{graphic_content.length} graphics not shown:\n #{graphic_content.to_yaml}"
  end

  test "signed-in preview sanitizes active HTML and shows dismissible banner" do
    template = Template.create!(name: "Preview Test Template")
    Position.create!(
      template: template,
      field: fields(:main),
      top: 0.0,
      left: 0.0,
      bottom: 1.0,
      right: 1.0,
      style: ""
    )
    preview_screen = Screen.create!(
      name: "Preview Test Screen",
      template: template,
      group: groups(:screen_two_owners)
    )
    feed = Feed.create!(name: "Preview Test Feed", group: groups(:feed_one_owners))
    html_content = RichText.create!(
      name: "Active HTML Preview Test",
      text: '<img src="x" onerror="window.__previewXssRan = true"><strong>Safe Preview Text</strong>',
      user: users(:admin),
      duration: 30,
      config: { render_as: "html" }
    )
    Submission.create!(content: html_content, feed: feed).update!(moderation_status: :approved)
    Subscription.create!(screen: preview_screen, field: fields(:main), feed: feed)

    sign_in users(:admin)
    visit frontend_player_url(preview_screen)

    assert_selector '[data-preview-mode="sanitized"]', wait: 10
    assert_text "Safe Preview Text", wait: 10
    assert_equal false, page.evaluate_script("Boolean(window.__previewXssRan)")

    find("#preview-mode-dismiss").click
    assert_no_selector '[data-preview-mode="sanitized"]'
  end
end
