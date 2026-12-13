# Setup new machine

```bash
brew install npm
brew install yarn
yarn global add react-scripts
yarn global add nodemon
```

Testing the app locally outside of docker from the project directory run
`yarn install`
`REACT_APP_SERVER_API_URL=<wherever your api is listening, by default should be http://localhost:8080> yarn start`

Use this URL to view the app locally:
<http://127.0.0.1:8080>

## Running as an Electron kiosk app

The Electron app (`electron/main.js`) serves `build/` on a local port and shows it fullscreen.
It replaces the "Start UI Server" + "Start Gate Monitor Browser" scheduled tasks; the API server
still runs separately. The API URL is baked in at build time, so set
`REACT_APP_SERVER_API_URL` before building if the API is not on `http://127.0.0.1:8080`.

`yarn build && yarn electron` runs it in a normal window for development
`yarn dist:win` builds the Windows kiosk app as a zip in `dist/`
`node electron/main.js` self-checks the file mapping (after `yarn build`)

Installing it on the kiosk PC (the app, the API server, and the Windows lockdown):
**[Kiosk install guide](docs/kiosk-install-guide.md)**. Staff exit: Ctrl+Alt+Del, **Lock**, then sign in as `admin` (Windows 11 removes Sign out in the kiosk account; Windows 10 keeps it).

## Running in your local docker

`docker build -t interimaginary:FIDS .`
`docker run -p 8081:5000 interimaginary:FIDS`

## Deploying to heroku (deploys the static app not the container)

`heroku login`
`git remote add heroku https://git.heroku.com/radiant-spire-33199.git`
`heroku config:set REACT_APP_SERVER_API_URL=https://still-fjord-81783.herokuapp.com`
`git push heroku main`
`heroku open`

To view the app directly:
<https://radiant-spire-33199.herokuapp.com/>

This project was bootstrapped with [Create React App](https://github.com/facebook/create-react-app).

## Available Scripts

In the project directory, you can run:

### `yarn start`

Runs the app in the development mode.
Open [http://localhost:3000](http://localhost:3000) to view it in the browser.

The page will reload if you make edits.
You will also see any lint errors in the console.

### `yarn test`

Launches the test runner in the interactive watch mode.
See the section about [running tests](https://facebook.github.io/create-react-app/docs/running-tests) for more information.

### `yarn build`

Builds the app for production to the `build` folder.
It correctly bundles React in production mode and optimizes the build for the best performance.

The build is minified and the filenames include the hashes.
Your app is ready to be deployed!

See the section about [deployment](https://facebook.github.io/create-react-app/docs/deployment) for more information.

### `yarn eject`

**Note: this is a one-way operation. Once you `eject`, you can’t go back!**

If you aren’t satisfied with the build tool and configuration choices, you can `eject` at any time. This command will remove the single build dependency from your project.

Instead, it will copy all the configuration files and the transitive dependencies (Webpack, Babel, ESLint, etc) right into your project so you have full control over them. All of the commands except `eject` will still work, but they will point to the copied scripts so you can tweak them. At this point you’re on your own.

You don’t have to ever use `eject`. The curated feature set is suitable for small and middle deployments, and you shouldn’t feel obligated to use this feature. However we understand that this tool wouldn’t be useful if you couldn’t customize it when you are ready for it.

## Learn More

You can learn more in the [Create React App documentation](https://facebook.github.io/create-react-app/docs/getting-started).

To learn React, check out the [React documentation](https://reactjs.org/).

### Code Splitting

This section has moved here: <https://facebook.github.io/create-react-app/docs/code-splitting>

### Analyzing the Bundle Size

This section has moved here: <https://facebook.github.io/create-react-app/docs/analyzing-the-bundle-size>

### Making a Progressive Web App

This section has moved here: <https://facebook.github.io/create-react-app/docs/making-a-progressive-web-app>

### Advanced Configuration

This section has moved here: <https://facebook.github.io/create-react-app/docs/advanced-configuration>

### Deployment

This section has moved here: <https://facebook.github.io/create-react-app/docs/deployment>

### `yarn build` fails to minify

This section has moved here: <https://facebook.github.io/create-react-app/docs/troubleshooting#npm-run-build-fails-to-minify>
