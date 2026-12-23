# frozen_string_literal: true

# XXX: sem os plugins que outras gems instalam no Minitest. O do Rails carregaria o Rails.
ENV["MT_NO_PLUGINS"] = "1"

require "json"
require "minitest/autorun"
require "open3"

# Em outro processo, para que só a `app_support` possa ter carregado as outras gems
describe "app_support" do

  let(:root) { File.expand_path("..", __dir__) }

  let(:script) do
    <<~RUBY
      require "json"
      require "app_support"

      Zeitwerk::Loader.eager_load_all

      # O que foi definido por algum arquivo daqui.
      #
      # XXX: só o `lib` de cada gem, e não a raiz: as dependências também podem estar nela, em `vendor/bundle`
      libs = Dir.glob(File.join(ARGV.fetch(0), "{,*/}lib/"))
      ours = Object.constants.select do |name|
        Object.const_source_location(name).first.to_s.start_with?(*libs)
      end

      $stdout.write JSON.generate(ours.sort)
    RUBY
  end

  it "loads the four gems, and defines nothing else" do
    lib = File.join(root, "lib")
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-I", lib, "-", root, stdin_data: script)
    assert status.success?, stderr

    _(JSON.parse(stdout)).must_equal %w[Abilities Actions Models Params]
  end

end
