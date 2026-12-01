module DraftStub
  def stub_draft(**replacements)
    replacements.each do |name, body|
      @draft_originals ||= {}
      @draft_originals[name] ||= Markets::Draft.method(name)
      Markets::Draft.define_singleton_method(name) { |**options| body.arity.zero? ? body.call : body.call(**options) }
    end
  end

  def restore_draft
    @draft_originals&.each { |name, original| Markets::Draft.define_singleton_method(name, original) }
  end
end

World(DraftStub)
After { restore_draft }
