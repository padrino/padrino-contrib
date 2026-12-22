require 'spec_helper'

describe Padrino::Contrib::AutoLocale do
  before :all do
    mock_app {
      register Padrino::Contrib::AutoLocale
      set :locales, [ :es, :en, :ru ]

      get('/') { 'root' }
      get('/bar') { 'bar' }
      get(:foo) { 'foo' }
    }
  end
  after(:each) { I18n.locale = I18n.default_locale }

  describe 'when requesting a localized path' do
    it 'sets I18n.locale to the requested locale' do
      expect { get '/ru' }.to change { I18n.locale }.to :ru
    end

    it 'returns 404 if requesting an unsupported locale' do
      get '/ja'
      expect(last_response).to be_not_found
    end
  end

  describe "when requesting the root path '/'" do
    it 'redirects to the default locale' do
      get '/'
      expect(last_response).to be_redirect
      follow_redirect!
      expect(last_request.path_info).to eq "/#{@app.locales.first}/"
    end

    it 'sets I18n.locale to the first locale' do
      expect { get '/' }.to change { I18n.locale }.to @app.locales.first
    end

    it "doesn't choke when the HTTP_ACCEPT_LANGUAGE header is not present" do
      expect do
        get '/', { }, 'HTTP_ACCEPT_LANGUAGE' => nil
      end.not_to raise_error
    end

    it 'picks the first language of the browser that the app has, by region first' do
      enforce, I18n.enforce_available_locales = I18n.enforce_available_locales, false # :zh has no translations here
      mock_app {
        register Padrino::Contrib::AutoLocale
        set :locales, [ :en, :ru, :pt_br, :zh, :zh_tw ]
        get('/') { 'root' }
      }
      {
        'pt-BR,pt;q=0.9' => 'pt_br',
        'zh-TW,zh;q=0.9' => 'zh_tw',
        'zh-CN' => 'zh',
        'ru-RU,en;q=0.5' => 'ru',
        'fr-FR, ru;q=0.8' => 'ru',
        'pt,fr' => 'en',
        ',;q=1' => 'en'
      }.each do |header, locale|
        I18n.locale = I18n.default_locale
        get '/', {}, 'HTTP_ACCEPT_LANGUAGE' => header
        expect([header, last_response['Location'][%r{/(\w+)/\z}, 1]]).to eq [header, locale]
      end
    ensure
      I18n.locale = I18n.default_locale
      I18n.enforce_available_locales = enforce
    end
  end

  describe 'when setting locale_exclusive_paths' do
    before :each do
      mock_app {
        register Padrino::Contrib::AutoLocale
        set :locales, [ :es, :en ]
        set :locale_exclusive_paths, [ '/unlocalized' ]
        get('/bar') { 'bar' }
        get('/unlocalized/path') { 'unlocalized path' }
      }
    end

    it 'returns 404 if the path is not excluded' do
      get '/bar'
      expect(last_response).to be_not_found
    end

    context 'when the path is excluded' do
      it 'does not prepend :lang to the route' do
        expect(@app.routes.last.original_path).not_to match /:lang/
      end

      it 'lets the request through' do
        get '/unlocalized/path'
        expect(last_response).to be_ok
        expect(last_response.body).to eq 'unlocalized path'
      end

      it 'sets I18n.locale to the first locale' do
        expect { get '/unlocalized/path' }.to change { I18n.locale }.to @app.locales.first
      end
    end

    context 'when routes that match any locale are defined first' do
      before :each do
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :es, :en ]
          set :locale_exclusive_paths, [ '/login', /admin/ ]
          get('/') { 'home' }
          get('/:slug') { "page #{params[:slug]}" }
          get('/login') { 'login' }
          get('/login/:id') { "login #{params[:id]}" }
        }
      end

      it 'serves each path from its own route' do
        bodies = %w[/login /login/3 /en /en/ /en/about /en/admin-tips].map { |path| get(path).body }
        expect(bodies).to eq [ 'login', 'login 3', 'home', 'home', 'page about', 'page admin-tips' ]
      end

      it 'leaves the filters and conditions of localized routes out' do
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :es, :en ]
          set :locale_exclusive_paths, [ '/login' ]
          controllers(:home) do
            before { headers 'X-Before' => '1' }
            after { headers 'X-After' => '1' }
            get(:index, :map => '/') { 'home' }
            get('/(:lang)?') { 'lang' }
          end
          get('/login') { 'login' }
        }
        get '/login'
        expect([ last_response.body, last_response.headers.keys & %w[X-Before X-After x-before x-after] ]).to eq [ 'login', [] ]
        expect(get('/en').headers['X-Before']).to eq '1'
      end

      it 'matches only the locales in a route that makes them optional' do
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :es, :en ]
          set :locale_exclusive_paths, [ '/about', '/account' ]
          get('(/:lang)?/about') { "about #{params[:lang].inspect}" }
          get('/account/about') { 'account' }
        }
        bodies = %w[/about /en/about /account/about].map { |path| get(path).body }
        expect(bodies).to eq [ 'about nil', 'about "en"', 'account' ]
      end

      it 'keeps the locales a route allows itself' do
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :es, :en ]
          get('/:lang/only', :lang => /en/) { 'only' }
        }
        expect(%w[/en/only /es/only].map { |path| get(path).status }).to eq [ 200, 404 ]
      end

      it 'localizes a route whose param only starts with lang' do
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :es, :en ]
          get('/books/:language') { params[:language] }
        }
        expect(get('/en/books/ruby').body).to eq 'ruby'
      end

      it 'does not take a hyphenated word for its first part' do
        allow(I18n.config).to receive(:enforce_available_locales).and_return(false)
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :pt, :'pt-BR' ]
          get('/foo') { "#{I18n.locale} #{switch_to_lang(:pt)}" }
        }
        expect(get('/pt-BR/foo').body).to eq 'pt-BR /pt/foo'
      end

      it 'serves the path of a locale in other formats, and a locale followed by more' do
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :es, :en ]
          get(:home, :map => '/:lang', :provides => [:html, :json]) { "#{content_type} #{I18n.locale} #{switch_to_lang(:es)}" }
          get('/:lang-:country/shop') { "#{I18n.locale} #{params[:country]}" }
        }
        bodies = %w[/en /en.json /en-us/shop].map { |path| get(path).body }
        expect(bodies).to eq [ 'html en /es', 'json en /es.json', 'en us' ]
      end

      it 'reads a locale only as a whole word' do
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :es, :en ]
          set :locale_exclusive_paths, [ '/entry', '/essay' ]
          %w[/entry /essay].each { |path| get(path) { "#{I18n.locale} #{switch_to_lang(:en)}" } }
        }
        expect(%w[/entry /essay].map { |path| get(path).body }).to eq [ 'es /entry', 'es /essay' ]
      end

      it 'takes :lang with any character after it that cannot be part of the name' do
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :es, :en ]
          get("/:lang\u00e9") { "accent #{params[:lang]}" }
          get('/en/books/:lang') { "book #{params[:lang]}" }
        }
        expect(%w[/en%C3%A9 /en/books/ruby].map { |path| get(path).body }).to eq [ 'accent en', 'book ruby' ]
      end

      it 'excludes a path that serves several formats' do
        mock_app {
          register Padrino::Contrib::AutoLocale
          set :locales, [ :es, :en ]
          set :locale_exclusive_paths, [ '/admin', /\A\/api\z/ ]
          get('/') { 'home' }
          get('/admin', :provides => [ :html, :js ]) { "admin #{content_type}" }
          get('/api', :provides => [ :json ]) { "api #{content_type}" }
        }
        expect(%w[/admin /admin.js /api.json].map { |path| get(path).body }).to eq [ 'admin html', 'admin js', 'api json' ]
        expect(get('/en/admin')).to be_not_found
      end

      it 'returns 404 for an excluded path without a route' do
        get '/admin'
        expect(last_response).to be_not_found
      end
    end

    context 'when the path is the excluded path itself' do
      before :each do
        @app.post('/unlocalized') { 'unlocalized exact' }
        @app.get('/unlocalizedfoo') { 'not excluded' }
      end

      it 'does not prepend :lang to the route' do
        expect(@app.routes.map(&:path)).to include '/unlocalized'
        expect(@app.routes.map(&:path)).not_to include '/:lang/unlocalized'
      end

      it 'lets the request through' do
        post '/unlocalized'
        expect(last_response).to be_ok
        expect(last_response.body).to eq 'unlocalized exact'
      end

      it 'still localizes paths that only share the prefix' do
        get '/unlocalizedfoo'
        expect(last_response).to be_not_found
        get '/en/unlocalizedfoo'
        expect(last_response.body).to eq 'not excluded'
      end
    end

    it 'allows excluding the root path "/"' do
      @app.locale_exclusive_paths << /^\/?$/
      @app.get('/') { 'root path' }
      get '/'
      expect(last_response).not_to be_redirect
      expect(last_response.body).to eq 'root path'
    end
  end

  describe 'overloaded #url' do
    before(:each) { get '/en' }

    it 'prepends the current lang' do
      expect(@app.url(:foo)).to eq '/en/foo'
    end

    it 'allows overriding lang' do
      expect(@app.url(:foo, :lang => 'ru')).to eq '/ru/foo'
    end
  end

  describe '#switch_to_lang' do
    before :all do
      mock_app {
        register Padrino::Contrib::AutoLocale
        set :locales, [ :es, :en ]
        set :locale_exclusive_paths, [ /^\/?$/, '/unlocalized' ]

        get('/(:lang)?') { switch_to_lang(:en) }
        get('/unlocalized/path') { switch_to_lang(:en) }
        get('/unlocalized/estate') { switch_to_lang(:en) }
      }
    end

    it 'returns the current localized path switched to the requested lang' do
      get '/es'
      expect(last_response.body).to eq '/en'
    end

    it 'switches the unlocalized root path to the requested lang' do
      get '/'
      expect(last_response.body).to eq '/en'
    end

    it 'returns the same path if the path is not localized' do
      get '/unlocalized/path'
      expect(last_response.body).to eq '/unlocalized/path'
    end

    it 'only replaces a leading locale segment' do
      get '/unlocalized/estate'
      expect(last_response.body).to eq '/unlocalized/estate'
    end
  end

  describe 'with several applications' do
    it 'uses the excluded paths of the application serving the request' do
      excluding_root = mock_app {
        register Padrino::Contrib::AutoLocale
        set :locales, [ :en ]
        set :locale_exclusive_paths, [ /^\/?$/ ]
        get('/') { 'root path' }
      }
      localized = mock_app {
        register Padrino::Contrib::AutoLocale
        set :locales, [ :en ]
      }

      expect(Rack::MockRequest.new(localized).get('/')).to be_redirect
      response = Rack::MockRequest.new(excluding_root).get('/')
      expect(response).not_to be_redirect
      expect(response.body).to eq 'root path'
    end
  end

  describe 'when mounted at a sub-path' do
    before :each do
      blog = mock_app {
        register Padrino::Contrib::AutoLocale
        set :locales, [ :en, :de ]
        set :uri_root, '/blog'

        get(:posts) { switch_to_lang(:de) }
      }
      @app = Padrino::Router.new(:path => '/blog', :to => blog)
    end

    around :each do |example|
      base_uri = ENV.delete('RACK_BASE_URI')
      begin
        example.run
      ensure
        base_uri ? ENV['RACK_BASE_URI'] = base_uri : ENV.delete('RACK_BASE_URI')
      end
    end

    it 'redirects the root path to the localized root under the mount point' do
      get '/blog/'
      expect(last_response).to be_redirect
      expect(URI(last_response.location).path).to eq '/blog/en/'
    end

    it 'redirects the root path under RACK_BASE_URI' do
      ENV['RACK_BASE_URI'] = '/sub'
      get '/blog/'
      expect(last_response).to be_redirect
      expect(URI(last_response.location).path).to eq '/sub/blog/en/'
    end

    it 'switches the lang of a localized path under the mount point' do
      get '/blog/en/posts'
      expect(last_response.body).to eq '/blog/de/posts'
    end

    it 'switches the lang of a localized path under RACK_BASE_URI' do
      ENV['RACK_BASE_URI'] = '/sub'
      get '/blog/en/posts'
      expect(last_response.body).to eq '/sub/blog/de/posts'
    end
  end
end
