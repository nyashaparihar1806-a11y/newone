const express = require('express');
const mongoose = require('mongoose');
const http = require('http');
const socketIo = require('socket.io');
const cors = require('cors');

const app = express();
const server = http.createServer(app);
const io = socketIo(server, {
    cors: {
        origin: "*",
        methods: ["GET", "POST"]
    }
});

app.use(cors({
    origin: "*",
    methods: ["GET", "POST"]
}));

app.use(express.json());

mongoose.connect('mongodb://127.0.0.1:27017/kahoot')
    .then(() => console.log('MongoDB connected!'))
    .catch(err => console.log('Error:', err));


const playerSchema = new mongoose.Schema({
    name: String,
    score: Number,
    pin: String,
    answeredAt: Number,
});
const Player = mongoose.model('Player', playerSchema);


let roomState = {
    state: 'lobby',
    currentQuestion: 0,
    questionStartTime: 0,
};

const questions = [
    {
        question: 'India ki capital kya hai?',
        options: ['Mumbai', 'Delhi', 'Chennai', 'Kolkata'],
        correct: 'Delhi',
        time: 20,
    },
    {
        question: '2 + 2 = ?',
        options: ['3', '4', '5', '6'],
        correct: '4',
        time: 20,
    },
    {
        question: 'Flutter kis company ne banaya?',
        options: ['Apple', 'Microsoft', 'Google', 'Meta'],
        correct: 'Google',
        time: 20,
    },
];

app.get('/', (req, res) => {
    res.json({ message: 'Server chal raha hai!' });
});


app.post('/join', async (req, res) => {
    const { name, pin } = req.body;

    const exists = await Player.findOne({ name, pin });
    if (exists) {
        return res.json({
            success: false,
            message: 'Naam pehle se liya hua hai!'
        });
    }

    const player = new Player({
        name,
        pin,
        score: 0,
        answeredAt: 0,
    });
    await player.save();

    io.emit('player_joined', { name });

    res.json({
        success: true,
        message: `${name} join ho gaya!`
    });
});

app.post('/score', async (req, res) => {
    const { name, score } = req.body;

    await Player.updateOne(
        { name },
        { score }
    );

    const players = await Player.find()
        .sort({ score: -1 });
    io.emit('leaderboard_update', { players });

    res.json({ success: true });
});


app.get('/leaderboard', async (req, res) => {
    const players = await Player.find()
        .sort({ score: -1 });
    res.json({ leaderboard: players });
});


app.get('/start', (req, res) => {
    roomState.state = 'question';
    roomState.currentQuestion = 0;
    roomState.questionStartTime = Date.now();

    io.emit('new_question', {
        question: questions[0],
        index: 0,
        total: questions.length,
    });

    res.json({ message: 'Game started!' });
});

io.on('connection', (socket) => {
    console.log('Player connected!');

    socket.emit('state_update', roomState);

    socket.on('start_game', () => {
        roomState.state = 'question';
        roomState.currentQuestion = 0;
        roomState.questionStartTime = Date.now();

        io.emit('state_update', roomState);
        io.emit('new_question', {
            question: questions[0],
            index: 0,
            total: questions.length,
        });
    });

    socket.on('submit_answer', async (data) => {
        const { name, answer, timeLeft } = data;

        const currentQ = questions[roomState.currentQuestion];
        let points = 0;

        if (answer === currentQ.correct) {
            points = 100 + (timeLeft * 10);
        }

        const player = await Player.findOne({ name });
        if (player) {
            player.score += points;
            await player.save();
        }

        socket.emit('answer_result', {
            correct: answer === currentQ.correct,
            points,
            correctAnswer: currentQ.correct,
        });

        const players = await Player.find()
            .sort({ score: -1 });
        io.emit('leaderboard_update', { players });
    });

    socket.on('next_question', () => {
        roomState.currentQuestion++;

        if (roomState.currentQuestion >= questions.length) {
            roomState.state = 'leaderboard';
            io.emit('state_update', roomState);
            io.emit('game_over', {});
        } else {
            roomState.questionStartTime = Date.now();
            io.emit('new_question', {
                question: questions[roomState.currentQuestion],
                index: roomState.currentQuestion,
                total: questions.length,
            });
        }
    });

    socket.on('disconnect', () => {
        console.log('Player disconnected!');
    });
});

server.listen(3000, () => {
    console.log('Server port 3000 pe ready!');
});
