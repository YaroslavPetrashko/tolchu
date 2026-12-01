Before("@composer_ai") do
  @composer_ai_methods = %i[available? call review].to_h { |name| [ name, Markets::Draft.method(name) ] }
  Markets::Draft.define_singleton_method(:available?) { true }
  Markets::Draft.define_singleton_method(:call) do |**|
    { question: "Will the AI clip land?", outcomes: [ "Yes", "No" ], answer: 0, freeze_at: 1.8 }
  end
  Markets::Draft.define_singleton_method(:review) { |**| { freeze_at: 1.2 } }
end

After("@composer_ai") do
  @composer_ai_methods&.each { |name, original| Markets::Draft.define_singleton_method(name, original) }
end
